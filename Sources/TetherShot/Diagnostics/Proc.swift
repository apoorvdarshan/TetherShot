import Foundation

/// Tiny async wrapper around `Process` for shelling out to CLI tools, with a
/// hard timeout and Homebrew on PATH (a Finder-launched app's PATH is bare).
enum Proc {
    struct Result {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    struct DataResult {
        let status: Int32
        let stdout: Data
        let stderr: String
        let timedOut: Bool
    }

    static func run(_ launchPath: String, _ arguments: [String], timeout: TimeInterval) async -> Result {
        let result = await runData(launchPath, arguments, timeout: timeout)
        return Result(
            status: result.status,
            stdout: String(data: result.stdout, encoding: .utf8) ?? "",
            stderr: result.stderr
        )
    }

    static func runData(
        _ launchPath: String,
        _ arguments: [String],
        timeout: TimeInterval,
        idleTimeout: TimeInterval? = nil,
        onProgress: (@Sendable (Int) -> Void)? = nil
    ) async -> DataResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: runDataBlocking(
                    launchPath, arguments, timeout: timeout, idleTimeout: idleTimeout, onProgress: onProgress
                ))
            }
        }
    }

    private static func runDataBlocking(
        _ launchPath: String,
        _ arguments: [String],
        timeout: TimeInterval,
        idleTimeout: TimeInterval?,
        onProgress: (@Sendable (Int) -> Void)?
    ) -> DataResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        process.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
        } catch {
            return DataResult(status: -1, stdout: Data(), stderr: error.localizedDescription, timedOut: false)
        }

        let deadline = DispatchTime.now() + timeout
        let activity = DispatchSemaphore(value: 0)
        // Drain pipes concurrently. Only stdout advances a transfer's idle
        // deadline, so diagnostic output can't keep a stuck command alive.
        var outData = Data()
        var errData = Data()
        let drain = DispatchGroup()
        drain.enter()
        DispatchQueue.global().async {
            defer { drain.leave() }
            let reader = outPipe.fileHandleForReading
            if idleTimeout == nil && onProgress == nil {
                outData = reader.readDataToEndOfFile()
                return
            }
            while true {
                let chunk = reader.availableData
                if chunk.isEmpty { break }
                outData.append(chunk)
                activity.signal()
                onProgress?(outData.count)
            }
        }
        drain.enter()
        DispatchQueue.global().async { errData = errPipe.fileHandleForReading.readDataToEndOfFile(); drain.leave() }

        let exited = DispatchGroup()
        exited.enter()
        DispatchQueue.global().async {
            process.waitUntilExit()
            exited.leave()
            activity.signal()
        }
        while DispatchTime.now() < deadline {
            let next = idleTimeout.map { min(deadline, .now() + $0) } ?? deadline
            if activity.wait(timeout: next) == .timedOut || !process.isRunning { break }
        }
        let timedOut = process.isRunning
        if timedOut {
            process.terminate()
            if exited.wait(timeout: .now() + 2) == .timedOut {
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
                return DataResult(status: -1, stdout: Data(), stderr: "Command timed out.", timedOut: true)
            }
        }

        guard drain.wait(timeout: .now() + 3) == .success else {
            return DataResult(status: -1, stdout: Data(), stderr: "Output timed out.", timedOut: true)
        }
        return DataResult(
            status: timedOut ? -1 : process.terminationStatus,
            stdout: outData,
            stderr: String(data: errData, encoding: .utf8) ?? "",
            timedOut: timedOut
        )
    }
}
