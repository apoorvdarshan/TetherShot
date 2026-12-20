import XCTest
@testable import TetherShot

final class AndroidTransferTests: XCTestCase {
    private let serial = "adb-phone-test._adb-tls-connect._tcp"
    private let png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="

    private func backend(retrySucceeds: Bool) throws -> AndroidCapture {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("fake-adb-\(UUID())")
        let script = """
        #!/bin/sh
        case "$*" in
          "devices -l") printf 'List of devices attached\\n\(serial) device model:Test\\n' ;;
          "-s \(serial) shell echo ok") echo ok ;;
          "-s \(serial) exec-out screencap -p") printf '%s' '\(png)' | /usr/bin/base64 -D | head -c 20 ;;
          "-s \(serial) shell -T screencap -p") printf '%s' '\(png)' | /usr/bin/base64 -D | head -c \(retrySucceeds ? 68 : 20) ;;
          *) exit 1 ;;
        esac
        """
        try script.write(to: file, atomically: true, encoding: .utf8)
        addTeardownBlock { try FileManager.default.removeItem(at: file) }
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
        return AndroidCapture(adbPath: file.path)
    }

    func testIncompleteWirelessPNGIsReplacedByCompleteRetry() async throws {
        let adb = try backend(retrySucceeds: true)
        let device = CaptureDevice(id: serial, name: "Test", connection: .androidWireless)
        let retry = expectation(description: "Retry once")
        let progress = expectation(description: "Report complete byte count")
        let expected = try XCTUnwrap(Data(base64Encoded: png))
        let result = try await adb.capture(device: device, onRetry: { retry.fulfill() }) { bytes in
            if bytes == expected.count { progress.fulfill() }
        }
        XCTAssertEqual(result, expected)
        await fulfillment(of: [retry, progress], timeout: 1, enforceOrder: true)
    }

    func testTwoTruncatedPNGsFailInsteadOfSavingPartialData() async throws {
        let adb = try backend(retrySucceeds: false)
        do {
            _ = try await adb.capture(deviceID: serial)
            XCTFail("Accepted truncated PNG")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("Wi-Fi transfer stalled"))
        }
    }

    func testOnlyTheRequestedBonjourServiceAllowsReconnect() {
        let services = "adb-phone-test (2)\t_adb-tls-connect._tcp\t192.0.2.1:12345"
        XCTAssertFalse(AndroidDeviceParser.isAdvertised(serial, in: services))
        XCTAssertTrue(AndroidDeviceParser.isAdvertised("adb-phone-test (2)._adb-tls-connect._tcp", in: services))
    }

    func testProgressExtendsIdleDeadline() async {
        let result = await Proc.runData("/bin/sh", ["-c", "for i in 1 2 3 4 5; do printf x; sleep 0.2; done"],
                                        timeout: 5, idleTimeout: 0.7)
        XCTAssertFalse(result.timedOut)
        XCTAssertEqual(result.stdout, Data("xxxxx".utf8))
    }

    func testDiagnosticsDoNotExtendIdleDeadline() async {
        let result = await Proc.runData("/bin/sh", ["-c", "printf x; for i in 1 2 3 4 5; do echo log >&2; sleep 0.2; done"],
                                        timeout: 5, idleTimeout: 0.7)
        XCTAssertTrue(result.timedOut)
        XCTAssertEqual(result.stdout, Data("x".utf8))
    }

    func testHardDeadlineStillAppliesDuringProgress() async {
        let result = await Proc.runData("/bin/sh", ["-c", "for i in 1 2 3 4 5; do printf x; sleep 0.2; done"],
                                        timeout: 0.7, idleTimeout: 2)
        XCTAssertTrue(result.timedOut)
        XCTAssertFalse(result.stdout.isEmpty)
    }
}
