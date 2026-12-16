import AppKit
import Foundation

final class CodexAppOpener: @unchecked Sendable {
    private let executableLocator: CodexExecutableLocating
    private let workspaceStateStore: CodexWorkspaceStateStore
    private let codexAppURL: URL
    private let codexBundleIdentifier: String
    private let runningApplicationsProvider: (String) -> [NSRunningApplication]
    private let applicationLauncher: (URL) async throws -> Void

    init(
        executableLocator: CodexExecutableLocating = DefaultCodexExecutableLocator(),
        workspaceStateStore: CodexWorkspaceStateStore = CodexWorkspaceStateStore(),
        codexAppURL: URL = URL(fileURLWithPath: "/Applications/Codex.app"),
        codexBundleIdentifier: String = "com.openai.codex",
        runningApplicationsProvider: @escaping (String) -> [NSRunningApplication] = { bundleIdentifier in
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
        },
        applicationLauncher: @escaping (URL) async throws -> Void = { url in
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    ) {
        self.executableLocator = executableLocator
        self.workspaceStateStore = workspaceStateStore
        self.codexAppURL = codexAppURL
        self.codexBundleIdentifier = codexBundleIdentifier
        self.runningApplicationsProvider = runningApplicationsProvider
        self.applicationLauncher = applicationLauncher
    }

    func openCodex(relaunchIfRunning: Bool) async throws {
        if FileManager.default.fileExists(atPath: codexAppURL.path) {
            if relaunchIfRunning {
                try await restartCodexAppIfNeeded()
            } else if activateRunningCodexAppIfPresent() {
                return
            }

            _ = try workspaceStateStore.sanitizePersistedWorkspaceState()
            try await applicationLauncher(codexAppURL)
            return
        }

        let executableURL = try executableLocator.findExecutableURL()
        let process = Process()
        process.executableURL = executableURL
        process.arguments = ["app"]
        try process.run()
    }

    func logout(environment: [String: String] = ProcessInfo.processInfo.environment) async throws {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                do {
                    try self.runCodex(arguments: ["logout"], environment: environment)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func launchLoginInTerminal(environment: [String: String]) throws {
        let executableURL = try executableLocator.findExecutableURL()
        let codexHome = environment["CODEX_HOME"] ?? ""
        let command = [
            "clear",
            "echo 'CodexPeek account sign-in'",
            "echo",
            "CODEX_HOME=\(shellQuoted(codexHome)) \(shellQuoted(executableURL.path)) login"
        ].joined(separator: "; ")

        try runProcess(
            executableURL: URL(fileURLWithPath: "/usr/bin/osascript"),
            arguments: [
                "-e", "tell application \"Terminal\"",
                "-e", "activate",
                "-e", "do script \(appleScriptQuoted(command))",
                "-e", "end tell"
            ],
            environment: ProcessInfo.processInfo.environment
        )
    }

    private func restartCodexAppIfNeeded() async throws {
        let runningApps = runningApplicationsProvider(codexBundleIdentifier)
        guard !runningApps.isEmpty else {
            return
        }

        for app in runningApps {
            _ = app.terminate()
        }

        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            if runningApplicationsProvider(codexBundleIdentifier).isEmpty {
                return
            }
            try await Task.sleep(for: .milliseconds(150))
        }

        for app in runningApplicationsProvider(codexBundleIdentifier) {
            _ = app.forceTerminate()
        }

        let forcedDeadline = Date().addingTimeInterval(2)
        while Date() < forcedDeadline {
            if runningApplicationsProvider(codexBundleIdentifier).isEmpty {
                return
            }
            try await Task.sleep(for: .milliseconds(150))
        }

        throw CodexUsageError.processFailed("Codex app did not quit cleanly")
    }

    private func activateRunningCodexAppIfPresent() -> Bool {
        guard let app = runningApplicationsProvider(codexBundleIdentifier).first else {
            return false
        }

        return app.activate(options: [.activateAllWindows])
    }

    private func runCodex(arguments: [String], environment: [String: String]) throws {
        let executableURL = try executableLocator.findExecutableURL()
        try runProcess(
            executableURL: executableURL,
            arguments: arguments,
            environment: environment
        )
    }

    private func runProcess(
        executableURL: URL,
        arguments: [String],
        environment: [String: String],
        timeout: TimeInterval = 15
    ) throws {
        let process = Process()
        let stderrPipe = Pipe()

        process.executableURL = executableURL
        process.arguments = arguments
        process.standardError = stderrPipe
        process.environment = environment

        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        if finished.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            throw CodexUsageError.timedOut
        }

        guard process.terminationStatus == 0 else {
            let stderr = String(data: stderrPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "Unknown error"
            throw CodexUsageError.processFailed(stderr)
        }
    }

    private func shellQuoted(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "'", with: "'\"'\"'")
        return "'\(escaped)'"
    }

    private func appleScriptQuoted(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}
