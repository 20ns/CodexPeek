import Foundation

final class DefaultCodexExecutableLocator: CodexExecutableLocating, @unchecked Sendable {
    private let environment: [String: String]
    private let fileManager: FileManager
    // Shared by every locator instance, so the login shell runs at most once a minute app-wide.
    private static let lock = NSLock()
    nonisolated(unsafe) private static var shellResult: URL?
    nonisolated(unsafe) private static var lastShellAttempt: Date?

    init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        fileManager: FileManager = .default
    ) {
        self.environment = environment
        self.fileManager = fileManager
    }

    func findExecutableURL() throws -> URL {
        if let explicitPath = environment["CODEX_CLI_PATH"] {
            let expanded = NSString(string: explicitPath).expandingTildeInPath
            if isExecutable(at: expanded) {
                return URL(fileURLWithPath: expanded)
            }
        }

        let searchPaths = orderedUnique(pathComponents() + [
            "/opt/homebrew/bin",
            "/opt/homebrew/sbin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
            NSString(string: "~/.local/bin").expandingTildeInPath,
            NSString(string: "~/Library/pnpm").expandingTildeInPath,
            NSString(string: "~/.local/share/pnpm").expandingTildeInPath,
            NSString(string: "~/.cargo/bin").expandingTildeInPath,
            NSString(string: "~/.bun/bin").expandingTildeInPath,
            NSString(string: "~/bin").expandingTildeInPath,
            NSString(string: "~/.volta/bin").expandingTildeInPath,
            NSString(string: "~/.npm-global/bin").expandingTildeInPath,
            NSString(string: "~/.local/share/mise/shims").expandingTildeInPath,
            NSString(string: "~/.asdf/shims").expandingTildeInPath
        ] + nvmBinDirectories())

        for path in searchPaths where !path.isEmpty {
            let candidate = URL(fileURLWithPath: path).appendingPathComponent("codex")
            if isExecutable(at: candidate.path) {
                return candidate
            }
        }

        if let url = locateViaLoginShell() {
            return url
        }

        throw CodexUsageError.codexExecutableNotFound
    }

    private func nvmBinDirectories() -> [String] {
        let root = NSString(string: "~/.nvm/versions/node").expandingTildeInPath
        let versions = (try? fileManager.contentsOfDirectory(atPath: root)) ?? []
        return versions.sorted { $0.compare($1, options: .numeric) == .orderedDescending }.map { "\(root)/\($0)/bin" }
    }

    /// A Finder-launched app has a bare PATH, so ask the user's login shell where `codex` lives.
    /// Successes are cached; failures are retried at most once a minute.
    // ponytail: `-lc` skips ~/.zshrc, so tools put on PATH only there are missed; set CODEX_CLI_PATH instead.
    private func locateViaLoginShell() -> URL? {
        Self.lock.lock()
        defer { Self.lock.unlock() }

        if let shellResult = Self.shellResult, isExecutable(at: shellResult.path) {
            return Self.shellResult
        }
        if let lastShellAttempt = Self.lastShellAttempt, Date().timeIntervalSince(lastShellAttempt) < 60 {
            return nil
        }
        Self.lastShellAttempt = Date()

        let process = Process()
        let output = Pipe()
        let finished = DispatchSemaphore(value: 0)
        process.executableURL = URL(fileURLWithPath: environment["SHELL"] ?? "/bin/zsh")
        process.arguments = ["-lc", "command -v codex"]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        process.terminationHandler = { _ in finished.signal() }

        guard (try? process.run()) != nil else { return nil }
        if finished.wait(timeout: .now() + 3) == .timedOut {
            process.terminate()
            return nil
        }

        let text = String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        guard let path = text.split(separator: "\n").map(String.init).last(where: { $0.hasPrefix("/") }),
              isExecutable(at: path) else {
            return nil
        }
        Self.shellResult = URL(fileURLWithPath: path)
        return Self.shellResult
    }

    private func isExecutable(at path: String) -> Bool {
        fileManager.isExecutableFile(atPath: path)
    }

    private func pathComponents() -> [String] {
        (environment["PATH"] ?? "")
            .split(separator: ":")
            .map(String.init)
    }

    private func orderedUnique(_ paths: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []

        for path in paths where !path.isEmpty && seen.insert(path).inserted {
            result.append(path)
        }

        return result
    }
}
