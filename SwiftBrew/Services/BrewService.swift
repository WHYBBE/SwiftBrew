import Foundation

actor BrewService {
    static let shared = BrewService()

    let brewPath = "/opt/homebrew/bin/brew"
    let cellarPath = "/opt/homebrew/Cellar"
    let caskroomPath = "/opt/homebrew/Caskroom"

    var cachedPackages: [BrewPackage]?
    var cacheDate: Date?
    let cacheTTL: TimeInterval = 120

    var runningProcesses: [String: Process] = [:]
    private var processCounter = 0

    typealias OutputStream = AsyncThrowingStream<String, Error>

    func nextProcessID(_ prefix: String) -> String {
        processCounter += 1
        return "\(prefix)-\(processCounter)"
    }

    /// Environment for brew subprocesses: proxy + PATH/HOME so GUI launches work.
    func processEnvironment(proxySettings: ProxySettings) -> [String: String] {
        var env = proxySettings.environmentVariables()

        let brewBin = "/opt/homebrew/bin"
        let existingPath = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        let parts = existingPath.split(separator: ":").map(String.init)
        if !parts.contains(brewBin) {
            env["PATH"] = brewBin + ":" + existingPath
        }

        if env["HOME"] == nil || env["HOME"]?.isEmpty == true {
            env["HOME"] = NSHomeDirectory()
        }
        if env["USER"] == nil || env["USER"]?.isEmpty == true {
            env["USER"] = NSUserName()
        }
        if env["LANG"] == nil {
            env["LANG"] = "en_US.UTF-8"
        }
        if env["LC_ALL"] == nil {
            env["LC_ALL"] = "en_US.UTF-8"
        }

        return env
    }

    func createProcess(_ arguments: [String], proxySettings: ProxySettings) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: brewPath)
        process.arguments = arguments
        process.environment = processEnvironment(proxySettings: proxySettings)
        return process
    }

    static func isCancelledExit(status: Int32, reason: Process.TerminationReason) -> Bool {
        status == 15 || status == SIGTERM || reason == .uncaughtSignal
    }

    /// Run brew and collect full stdout. Does not block the actor while waiting.
    func runProcess(
        _ arguments: [String],
        proxySettings: ProxySettings,
        taskID: String? = nil,
        allowNonZeroExit: Bool = false
    ) async throws -> String {
        let process = createProcess(arguments, proxySettings: proxySettings)
        let id = taskID ?? nextProcessID("run")
        runningProcesses[id] = process

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
        } catch {
            runningProcesses.removeValue(forKey: id)
            throw error
        }

        let result: (out: Data, err: Data, status: Int32, reason: Process.TerminationReason) =
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    continuation.resume(returning: (
                        outData,
                        errData,
                        process.terminationStatus,
                        process.terminationReason
                    ))
                }
            }

        runningProcesses.removeValue(forKey: id)

        if result.status != 0 {
            if Self.isCancelledExit(status: result.status, reason: result.reason) {
                throw BrewError.cancelled
            }
            if !allowNonZeroExit {
                let errMsg = String(data: result.err, encoding: .utf8) ?? ""
                throw BrewError.executionFailed(errMsg)
            }
        }

        let out = String(data: result.out, encoding: .utf8) ?? ""
        if allowNonZeroExit, result.status != 0 {
            let err = String(data: result.err, encoding: .utf8) ?? ""
            return out + err
        }
        return out
    }

    /// Streaming brew output. Process is registered on the actor before `run()`.
    func streamOutput(
        arguments: [String],
        proxySettings: ProxySettings,
        taskPrefix: String,
        allowNonZeroExit: Bool = false
    ) -> OutputStream {
        AsyncThrowingStream { continuation in
            Task {
                let process = self.createProcess(arguments, proxySettings: proxySettings)
                let processID = self.nextProcessID(taskPrefix)
                let outPipe = Pipe()
                let errPipe = Pipe()
                process.standardOutput = outPipe
                process.standardError = errPipe

                self.runningProcesses[processID] = process

                continuation.onTermination = { @Sendable _ in
                    if process.isRunning {
                        process.terminate()
                    }
                }

                let outFH = outPipe.fileHandleForReading
                let errFH = errPipe.fileHandleForReading
                let errBox = StringBox()

                outFH.readabilityHandler = { handle in
                    let data = handle.availableData
                    if data.isEmpty {
                        outFH.readabilityHandler = nil
                        return
                    }
                    if let text = String(data: data, encoding: .utf8) {
                        continuation.yield(text)
                    }
                }

                errFH.readabilityHandler = { handle in
                    let data = handle.availableData
                    if data.isEmpty {
                        errFH.readabilityHandler = nil
                        return
                    }
                    if let text = String(data: data, encoding: .utf8) {
                        errBox.value += text
                        continuation.yield(text)
                    }
                }

                do {
                    try process.run()
                } catch {
                    self.runningProcesses.removeValue(forKey: processID)
                    continuation.finish(throwing: error)
                    return
                }

                await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                    DispatchQueue.global(qos: .userInitiated).async {
                        process.waitUntilExit()
                        cont.resume()
                    }
                }

                outFH.readabilityHandler = nil
                errFH.readabilityHandler = nil

                let remainingOut = outFH.readDataToEndOfFile()
                if let text = String(data: remainingOut, encoding: .utf8), !text.isEmpty {
                    continuation.yield(text)
                }

                let remainingErr = errFH.readDataToEndOfFile()
                if let text = String(data: remainingErr, encoding: .utf8), !text.isEmpty {
                    errBox.value += text
                    continuation.yield(text)
                }

                self.runningProcesses.removeValue(forKey: processID)

                let status = process.terminationStatus
                let reason = process.terminationReason

                if status != 0 {
                    if Self.isCancelledExit(status: status, reason: reason) {
                        continuation.finish(throwing: BrewError.cancelled)
                    } else if allowNonZeroExit {
                        continuation.finish()
                    } else {
                        continuation.finish(throwing: BrewError.executionFailed(errBox.value))
                    }
                } else {
                    continuation.finish()
                }
            }
        }
    }

    nonisolated func streamViaShared(
        arguments: [String],
        proxySettings: ProxySettings,
        taskPrefix: String,
        allowNonZeroExit: Bool = false
    ) -> OutputStream {
        AsyncThrowingStream { continuation in
            Task {
                let stream = await BrewService.shared.streamOutput(
                    arguments: arguments,
                    proxySettings: proxySettings,
                    taskPrefix: taskPrefix,
                    allowNonZeroExit: allowNonZeroExit
                )
                do {
                    for try await chunk in stream {
                        continuation.yield(chunk)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    func cancelAll() {
        for (_, process) in runningProcesses {
            if process.isRunning {
                process.terminate()
            }
        }
        runningProcesses.removeAll()
    }

    func invalidateCache() {
        cachedPackages = nil
        cacheDate = nil
    }

    func isCacheValid() -> Bool {
        guard let cacheDate, cachedPackages != nil else { return false }
        return Date().timeIntervalSince(cacheDate) < cacheTTL
    }
}

// MARK: - Helpers

final class StringBox: @unchecked Sendable {
    var value = ""
}

enum BrewError: LocalizedError {
    case executionFailed(String)
    case parseError
    case brewNotFound
    case cancelled

    var errorDescription: String? {
        switch self {
        case .executionFailed(let msg): return "Brew command failed: \(msg)"
        case .parseError: return "Failed to parse brew output"
        case .brewNotFound: return "Homebrew not found"
        case .cancelled: return "Operation cancelled"
        }
    }
}
