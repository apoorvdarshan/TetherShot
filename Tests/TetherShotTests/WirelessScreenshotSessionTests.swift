import XCTest
@testable import TetherShot

final class WirelessScreenshotSessionTests: XCTestCase {
    private var helperURL: URL!

    override func setUpWithError() throws {
        helperURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("fake-wireless-helper-\(UUID().uuidString).sh")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: helperURL)
    }

    /// Stands in for scripts/wireless-screenshot.py using the same framing.
    private func session(helper script: String) throws -> WirelessScreenshotSession {
        try script.write(to: helperURL, atomically: true, encoding: .utf8)
        return WirelessScreenshotSession(pythonPath: "/bin/sh", helperPath: helperURL.path)
    }

    func testReturnsPayloadAndReusesHelper() async throws {
        let session = try session(helper: """
        while read command udid; do
          printf 'P\\000\\000\\000\\003'
          printf '%s' "$udid" | cut -c1-3 | tr -d '\\n'
        done
        """)

        let first = try await session.capture(deviceID: "abc-1")
        let second = try await session.capture(deviceID: "xyz-2")

        XCTAssertEqual(String(decoding: first, as: UTF8.self), "abc")
        XCTAssertEqual(String(decoding: second, as: UTF8.self), "xyz")
    }

    func testSurfacesHelperErrorMessage() async throws {
        let session = try session(helper: """
        while read command udid; do
          printf 'E\\000\\000\\000\\011no tunnel'
        done
        """)

        do {
            _ = try await session.capture(deviceID: "abc")
            XCTFail("Expected an error")
        } catch {
            XCTAssertEqual(error.localizedDescription, "no tunnel")
        }
    }

    func testShutdownStartsFreshHelperAfterRepair() async throws {
        let session = try session(helper: """
        result=new
        while read command udid; do
          printf 'P\\000\\000\\000\\003%s' "$result"
          result=old
        done
        """)
        let first = try await session.capture(deviceID: "phone")
        let second = try await session.capture(deviceID: "phone")
        session.shutdown()
        let repaired = try await session.capture(deviceID: "phone")
        XCTAssertEqual(String(decoding: first, as: UTF8.self), "new")
        XCTAssertEqual(String(decoding: second, as: UTF8.self), "old")
        XCTAssertEqual(String(decoding: repaired, as: UTF8.self), "new")
        session.shutdown()
    }

    func testStartsNewHelperAfterOneDies() async throws {
        // The first helper exits without replying; any later one answers.
        let marker = helperURL.appendingPathExtension("started")
        defer { try? FileManager.default.removeItem(at: marker) }
        let session = try session(helper: """
        if [ ! -e '\(marker.path)' ]; then
          touch '\(marker.path)'
          exit 1
        fi
        while read command udid; do
          printf 'P\\000\\000\\000\\002ok'
        done
        """)

        do {
            _ = try await session.capture(deviceID: "a")
            XCTFail("Expected the first helper to fail")
        } catch {}

        let png = try await session.capture(deviceID: "a")
        XCTAssertEqual(String(decoding: png, as: UTF8.self), "ok")
    }

    func testWarmIsSentOncePerDevice() async throws {
        // Repeated discovery passes call warm again; the session should drop the
        // duplicates instead of queueing more work ahead of a capture. The
        // helper records each warm it sees.
        let log = helperURL.appendingPathExtension("warm-log")
        defer { try? FileManager.default.removeItem(at: log) }
        let session = try session(helper: """
        while read command udid; do
          if [ "$command" = "warm" ]; then
            echo "$udid" >> '\(log.path)'
            printf 'K\\000\\000\\000\\000'
          else
            printf 'P\\000\\000\\000\\003png'
          fi
        done
        """)

        session.warm(deviceID: "abc")
        session.warm(deviceID: "abc")
        session.warm(deviceID: "abc")
        _ = try await session.capture(deviceID: "abc")

        let seen = (try? String(contentsOf: log, encoding: .utf8))?
            .split(whereSeparator: \.isNewline).count ?? 0
        XCTAssertEqual(seen, 1, "warm should be sent once per device")
    }

    func testWarmIsRetriedAfterFailure() async throws {
        // A warm that fails must clear its state, or the device would never be
        // warmed again. The fake helper fails warm once, then records.
        let marker = helperURL.appendingPathExtension("failed-once")
        let log = helperURL.appendingPathExtension("warm-log")
        defer {
            try? FileManager.default.removeItem(at: marker)
            try? FileManager.default.removeItem(at: log)
        }
        let session = try session(helper: """
        while read command udid; do
          if [ "$command" = "warm" ] && [ ! -e '\(marker.path)' ]; then
            touch '\(marker.path)'
            printf 'E\\000\\000\\000\\004boom'
          elif [ "$command" = "shot" ]; then
            printf 'P\\000\\000\\000\\003png'
          else
            if [ "$command" = "warm" ]; then echo "$udid" >> '\(log.path)'; fi
            printf 'K\\000\\000\\000\\000'
          fi
        done
        """)

        session.warm(deviceID: "abc")
        _ = try await session.capture(deviceID: "tick")   // flush the failed warm
        session.warm(deviceID: "abc")
        _ = try await session.capture(deviceID: "tick")

        let seen = (try? String(contentsOf: log, encoding: .utf8))?
            .split(whereSeparator: \.isNewline).count ?? 0
        XCTAssertEqual(seen, 1, "a failed warm should be retried")
    }

    func testForgetAllowsRewarm() async throws {
        // A device that goes away and returns must warm again.
        let log = helperURL.appendingPathExtension("warm-log")
        defer { try? FileManager.default.removeItem(at: log) }
        let session = try session(helper: """
        while read command udid; do
          if [ "$command" = "warm" ]; then echo "$udid" >> '\(log.path)'; fi
          if [ "$command" = "shot" ]; then printf 'P\\000\\000\\000\\003png'
          else printf 'K\\000\\000\\000\\000'; fi
        done
        """)

        session.warm(deviceID: "abc")
        _ = try await session.capture(deviceID: "tick")
        session.forget(deviceID: "abc")
        session.warm(deviceID: "abc")
        _ = try await session.capture(deviceID: "tick")

        let seen = (try? String(contentsOf: log, encoding: .utf8))?
            .split(whereSeparator: \.isNewline).count ?? 0
        XCTAssertEqual(seen, 2, "a forgotten device should warm again")
    }

    func testForgetNotifiesHelperBeforeRewarm() async throws {
        let log = helperURL.appendingPathExtension("commands")
        defer { try? FileManager.default.removeItem(at: log) }
        let session = try session(helper: """
        while read command udid; do
          echo "$command $udid" >> '\(log.path)'
          if [ "$command" = "shot" ]; then printf 'P\\000\\000\\000\\003png'
          else printf 'K\\000\\000\\000\\000'; fi
        done
        """)
        session.warm(deviceID: "abc")
        _ = try await session.capture(deviceID: "flush")
        session.forget(deviceID: "abc")
        session.warm(deviceID: "abc")
        _ = try await session.capture(deviceID: "flush")
        let commands = try String(contentsOf: log, encoding: .utf8)
        XCTAssertTrue(commands.contains("close abc\nwarm abc"))
    }

    func testNativeDevicesDecodesHelperList() async throws {
        let session = try session(helper: """
        while read command udid; do
          [ "$command" = list ] && printf 'J\\000\\000\\000\\016{"abc":"Noah"}'
        done
        """)

        let devices = await session.nativeDevices()

        XCTAssertEqual(devices, ["abc": "Noah"])
    }

    func testCapabilitiesRequireTheHelperToRespond() async throws {
        let supported = try session(helper: """
        while read command udid; do
          [ "$command" = caps ] && printf 'J\\000\\000\\000\\035{"native":true,"engine":true}'
        done
        """)
        let caps = await supported.capabilities()
        XCTAssertEqual(caps, ["native": true, "engine": true])

        let unsupported = try session(helper: """
        while read command udid; do
          printf 'E\\000\\000\\000\\004nope'
        done
        """)
        let fallback = await unsupported.capabilities()
        XCTAssertNil(fallback)
    }

    func testTransferTimeoutIsDistinctFromConnectionFailure() async throws {
        let helper = try session(helper: "while read command udid; do printf 'T\\000\\000\\000\\000'; done")
        do {
            _ = try await helper.capture(deviceID: "abc")
            XCTFail("Timed out transfer reported success")
        } catch {
            XCTAssertTrue(error is WirelessTransferTimeout)
        }
    }

    func testDiscoveryIncludesNativeOnlyPhonesAlongsideTunneledPhones() {
        let phones = WirelessCapture.discoveredPhones(
            tunneled: ["abc", "def"], native: ["abc": "Phone", "DEF": "Other", "ghi": "Third"],
            names: ["def": "Second"]
        )
        XCTAssertEqual(phones.map(\.captureID), ["abc", "def", "ghi"])
        XCTAssertEqual(phones.map(\.name), ["Phone", "Second", "Third"])
    }

    func testCLIUsesOnlyTheRequestedPhonesTunnel() {
        let tunnels = ["abc": ["utun1"], "def": []]
        XCTAssertEqual(WirelessCapture.transport(for: "abc", tunnels: tunnels), ["--tunnel", "abc"])
        XCTAssertEqual(WirelessCapture.transport(for: "def", tunnels: tunnels), ["--native", "--udid", "def"])
        XCTAssertEqual(WirelessCapture.transport(for: "ghi", tunnels: tunnels), ["--native", "--udid", "ghi"])
    }

    func testNativeDevicesIsEmptyWhenHelperCannotList() async throws {
        let session = try session(helper: """
        while read command udid; do
          printf 'E\\000\\000\\000\\004nope'
        done
        """)

        let devices = await session.nativeDevices()

        XCTAssertEqual(devices, [:])
    }

}
