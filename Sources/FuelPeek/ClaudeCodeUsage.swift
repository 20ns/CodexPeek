import Foundation

struct ClaudeCodeUsageSnapshot: Codable, Equatable, Sendable {
    var fiveHour: RateLimitWindowSnapshot?
    var sevenDay: RateLimitWindowSnapshot?
    /// A per-model weekly cap such as Fable's, only reported by the OAuth endpoint.
    var modelWeekly: RateLimitWindowSnapshot? = nil
    var modelWeeklyName: String? = nil
    var updatedAt: Date
    var isStale: Bool
}

/// The plan name Claude Code caches in `.claude.json` (`oauthAccount`), e.g. "Pro" or "Max 5x". Profile data only, no tokens.
enum ClaudeCodePlan {
    static func load(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> String? {
        let url = environment["CLAUDE_CONFIG_DIR"].flatMap { $0.isEmpty ? nil : $0 }
            .map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath).appendingPathComponent(".claude.json") }
            ?? homeDirectory.appendingPathComponent(".claude.json")
        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let account = root["oauthAccount"] as? [String: Any] else { return nil }
        return name(organizationType: account["organizationType"] as? String,
                    rateLimitTier: account["organizationRateLimitTier"] as? String)
    }

    static func name(organizationType: String?, rateLimitTier: String?) -> String? {
        guard let type = organizationType?.lowercased(), type.hasPrefix("claude_") else { return nil }
        let plan = type.dropFirst("claude_".count).capitalized
        // Tier looks like "default_claude_max_5x"; keep the multiplier when there is one.
        guard let multiplier = rateLimitTier?.split(separator: "_").last, multiplier.hasSuffix("x"),
              Int(multiplier.dropLast()) != nil else { return plan }
        return "\(plan) \(multiplier)"
    }
}

enum ClaudeCodeStatusLine {
    private static let staleAfter: TimeInterval = 5 * 60
    /// 9999-12-31T23:59:59Z so `Int(reset.timeIntervalSince(now))` cannot trap.
    private static let maxEpoch: TimeInterval = 253_402_300_799
    private static let helperName = ".codexpeek-statusline"
    private static var defaultConfigDirectory: URL {
        ClaudeCodeTokenUsageSource.defaultProjectsRoot().deletingLastPathComponent()
    }

    static var cacheURL: URL {
        defaultConfigDirectory.appendingPathComponent("codexpeek-usage.json")
    }

    static func capture(_ data: Data, at url: URL = cacheURL, now: Date = Date()) throws -> ClaudeCodeUsageSnapshot? {
        guard let incoming = try incomingWindows(data) else { return nil }
        let previous = try? readCache(url)
        // An idle Claude Code session re-renders old rate limits, so a capture must not lower a reading within one window.
        var stored = Cache(updatedAt: now, fiveHour: newer(incoming.fiveHour, previous?.fiveHour),
                           sevenDay: newer(incoming.sevenDay, previous?.sevenDay), modelWeekly: incoming.modelWeekly)
        // The statusline never carries the model cap, so keep the last OAuth reading instead of erasing it.
        if !incoming.reportsModelWeekly { stored.modelWeekly = previous?.modelWeekly }
        try writeCache(stored, to: url)
        return snapshot(stored, now: now)
    }

    /// Usage only grows within one reset window, so a lower reading is stale; an earlier reset means a window that already rolled over.
    private static func newer(_ incoming: Cache.Window?, _ previous: Cache.Window?) -> Cache.Window? {
        // A window the capture omits stays omitted: inheriting it would stamp an old reading as fresh.
        guard let incoming, let previous else { return incoming }
        guard let reset = incoming.resetsAt, let known = previous.resetsAt else { return incoming }
        if reset > known.addingTimeInterval(30) { return incoming }
        if reset < known.addingTimeInterval(-30) { return previous }
        return incoming.usedPercent >= previous.usedPercent ? incoming : previous
    }

    /// OAuth `/api/oauth/usage` JSON, normalized into the statusline cache shape before `capture`.
    static func captureOAuth(_ data: Data, at url: URL = cacheURL, now: Date = Date()) throws -> ClaudeCodeUsageSnapshot? {
        try capture(try canonicalUsage(data), at: url, now: now)
    }

    static func load(from url: URL = cacheURL, now: Date = Date()) throws -> ClaudeCodeUsageSnapshot? {
        guard let stored = try readCache(url) else { return nil }
        return snapshot(stored, now: now)
    }

    static func install(executableURL: URL, configDirectory: URL = defaultConfigDirectory) throws {
        let settingsURL = configDirectory.appendingPathComponent("settings.json")
        let helperURL = configDirectory.appendingPathComponent(helperName)
        let current = try readSettings(settingsURL)
        let command = statusCommand(helperURL: helperURL, previous: current.command)
        try FileManager.default.createDirectory(at: configDirectory, withIntermediateDirectories: true)
        try installHelper(from: executableURL, to: helperURL)
        guard command != current.command else { return }
        // A symlinked settings.json (dotfiles) must stay a symlink: write to its target, and keep the backup beside it.
        let realSettingsURL = settingsURL.resolvingSymlinksInPath()
        if current.existed {
            let backup = realSettingsURL.deletingLastPathComponent().appendingPathComponent("settings.json.codexpeek-backup")
            if !FileManager.default.fileExists(atPath: backup.path) {
                try FileManager.default.copyItem(at: realSettingsURL, to: backup)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backup.path)
            }
        }
        var root = current.root
        var status = root["statusLine"] as? [String: Any] ?? [:]
        if !(status["type"] is String) { status["type"] = "command" }
        status["command"] = command
        root["statusLine"] = status
        // ponytail: re-serialising sorts keys and drops comments/custom indentation; upgrade by patching just the statusLine text.
        try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            .write(to: realSettingsURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: realSettingsURL.path)
    }

    /// The statusline runs a private copy of the app, so refresh it after an upgrade; an old copy
    /// would rewrite the cache without fields it doesn't know, such as the model weekly cap.
    static func updateHelperIfInstalled(executableURL: URL, configDirectory: URL = defaultConfigDirectory) {
        let helperURL = configDirectory.appendingPathComponent(helperName)
        guard (try? isInstalled(configDirectory: configDirectory)) == true,
              let fresh = try? Data(contentsOf: executableURL),
              (try? Data(contentsOf: helperURL)) != fresh else { return }
        try? installHelper(from: executableURL, to: helperURL)
    }

    static func isInstalled(configDirectory: URL = defaultConfigDirectory) throws -> Bool {
        let helperURL = configDirectory.appendingPathComponent(helperName)
        guard let command = try readSettings(configDirectory.appendingPathComponent("settings.json")).command else {
            return false
        }
        return isBridgeCommand(command, helperURL: helperURL)
            && FileManager.default.isExecutableFile(atPath: helperURL.path)
    }

    private struct Cache: Codable {
        var updatedAt: Date
        var fiveHour: Window?
        var sevenDay: Window?
        var modelWeekly: Window? = nil
        struct Window: Codable {
            var usedPercent: Int
            var windowDurationMins: Int
            var resetsAt: Date?
            var name: String? = nil
        }
    }

    private struct Incoming {
        var fiveHour: Cache.Window?
        var sevenDay: Cache.Window?
        var modelWeekly: Cache.Window?
        var reportsModelWeekly = false
    }

    private struct SettingsFile {
        var root: [String: Any] = [:]
        var command: String?
        var existed = false
    }

    private enum Failure: LocalizedError, Equatable {
        case rejected, installFailed
        var errorDescription: String? {
            self == .rejected ? "Claude usage data was rejected." : "Claude local usage could not be installed."
        }
    }

    private static func canonicalUsage(_ data: Data) throws -> Data {
        let root: [String: Any]
        do {
            guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Failure.rejected }
            root = object
        } catch let error as Failure {
            throw error
        } catch { throw Failure.rejected }
        if root["rate_limits"] != nil { return data }
        var limits: [String: Any] = [:]
        for key in ["five_hour", "seven_day"] {
            if let window = try canonicalWindow(root[key]) { limits[key] = window }
        }
        limits["model_weekly"] = modelWeeklyWindow(root["limits"]) ?? NSNull()
        do { return try JSONSerialization.data(withJSONObject: ["rate_limits": limits]) } catch { throw Failure.rejected }
    }

    /// Undocumented `limits` entry (`kind: weekly_scoped`) for a per-model weekly cap. Read leniently:
    /// a shape change hides the row instead of rejecting the whole reading.
    private static func modelWeeklyWindow(_ raw: Any?) -> [String: Any]? {
        for limit in raw as? [[String: Any]] ?? [] where limit["kind"] as? String == "weekly_scoped" {
            let model = (limit["scope"] as? [String: Any])?["model"] as? [String: Any]
            guard let name = (model?["display_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  (1...24).contains(name.count),
                  var window = try? canonicalWindow(["utilization": limit["percent"] ?? NSNull(), "resets_at": limit["resets_at"] ?? NSNull()])
            else { continue }
            window["name"] = name
            return window
        }
        return nil
    }

    /// Missing, null, or blank utilization stays absent so capture does not turn it into 0.
    private static func canonicalWindow(_ raw: Any?) throws -> [String: Any]? {
        guard let raw, !(raw is NSNull) else { return nil }
        guard let object = raw as? [String: Any] else { throw Failure.rejected }
        var window: [String: Any] = [:]
        if let usage = object["utilization"] ?? object["used_percentage"], !(usage is NSNull) {
            if let text = usage as? String {
                if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { window["used_percentage"] = usage }
            } else {
                window["used_percentage"] = usage
            }
        }
        if let reset = object["resets_at"], !(reset is NSNull) {
            if let text = reset as? String {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    guard let date = Formatters.parseISO8601(trimmed) else { throw Failure.rejected }
                    window["resets_at"] = date.timeIntervalSince1970
                }
            } else {
                window["resets_at"] = reset
            }
        }
        return window.isEmpty ? nil : window
    }

    private static func incomingWindows(_ data: Data) throws -> Incoming? {
        let json: Any
        do { json = try JSONSerialization.jsonObject(with: data) } catch { throw Failure.rejected }
        guard let root = json as? [String: Any] else { throw Failure.rejected }
        guard let rawLimits = root["rate_limits"], !(rawLimits is NSNull) else { return nil }
        guard let limits = rawLimits as? [String: Any] else { throw Failure.rejected }
        var incoming = Incoming()
        incoming.fiveHour = try window(limits["five_hour"], minutes: 300)
        incoming.sevenDay = try window(limits["seven_day"], minutes: 10080)
        if let raw = limits["model_weekly"] {
            incoming.reportsModelWeekly = true
            if let name = (raw as? [String: Any])?["name"] as? String {
                incoming.modelWeekly = try? window(raw, minutes: 10080)
                incoming.modelWeekly?.name = name
            }
        }
        return (incoming.fiveHour == nil && incoming.sevenDay == nil) ? nil : incoming
    }

    private static func window(_ raw: Any?, minutes: Int) throws -> Cache.Window? {
        guard let raw, !(raw is NSNull) else { return nil }
        guard let object = raw as? [String: Any] else { throw Failure.rejected }
        let resetValue = object["resets_at"]
        guard let percentValue = object["used_percentage"], !(percentValue is NSNull) else {
            if let resetValue, !(resetValue is NSNull) { _ = try epoch(resetValue) }
            return nil
        }
        return Cache.Window(
            usedPercent: try percent(percentValue),
            windowDurationMins: minutes,
            resetsAt: try epoch(resetValue)
        )
    }

    private static func percent(_ value: Any) throws -> Int {
        guard let number = finiteNumber(value), number >= 0 else { throw Failure.rejected }
        return Int(min(number, 100).rounded())
    }

    /// Missing or null is unknown. Present values must be a finite epoch through year 9999.
    private static func epoch(_ value: Any?) throws -> Date? {
        guard let value, !(value is NSNull) else { return nil }
        guard let seconds = finiteNumber(value), seconds >= 0, seconds <= maxEpoch else { throw Failure.rejected }
        return Date(timeIntervalSince1970: seconds)
    }
    private static func finiteNumber(_ value: Any) -> Double? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        return number.doubleValue.isFinite ? number.doubleValue : nil
    }
    private static func readCache(_ url: URL) throws -> Cache? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let cache: Cache
        do { cache = try decoder.decode(Cache.self, from: Data(contentsOf: url)) } catch { throw Failure.rejected }
        _ = try epoch(cache.updatedAt.timeIntervalSince1970)
        for (window, minutes) in [(cache.fiveHour, 300), (cache.sevenDay, 10080), (cache.modelWeekly, 10080)] {
            guard let window else { continue }
            guard (0...100).contains(window.usedPercent), window.windowDurationMins == minutes else { throw Failure.rejected }
            _ = try epoch(window.resetsAt?.timeIntervalSince1970)
        }
        return cache
    }
    private static func writeCache(_ cache: Cache, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(cache).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    private static func snapshot(_ cache: Cache, now: Date) -> ClaudeCodeUsageSnapshot? {
        func live(_ window: Cache.Window?) -> RateLimitWindowSnapshot? {
            guard let window, window.resetsAt.map({ $0 > now }) ?? true else { return nil }
            return RateLimitWindowSnapshot(usedPercent: window.usedPercent, windowDurationMins: window.windowDurationMins, resetsAt: window.resetsAt)
        }
        let five = live(cache.fiveHour)
        let seven = live(cache.sevenDay)
        guard five != nil || seven != nil else { return nil }
        return ClaudeCodeUsageSnapshot(
            fiveHour: five,
            sevenDay: seven,
            modelWeekly: live(cache.modelWeekly),
            modelWeeklyName: cache.modelWeekly?.name,
            updatedAt: cache.updatedAt,
            isStale: !(0..<staleAfter).contains(now.timeIntervalSince(cache.updatedAt))
        )
    }
    private static func readSettings(_ url: URL) throws -> SettingsFile {
        guard FileManager.default.fileExists(atPath: url.path) else { return SettingsFile() }
        guard let root = try? JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any] else {
            throw Failure.installFailed
        }
        guard let rawStatus = root["statusLine"], !(rawStatus is NSNull) else {
            return SettingsFile(root: root, command: nil, existed: true)
        }
        guard let status = rawStatus as? [String: Any] else { throw Failure.installFailed }
        if let type = status["type"], !(type is NSNull), (type as? String) != "command" { throw Failure.installFailed }
        guard let rawCommand = status["command"], !(rawCommand is NSNull) else {
            return SettingsFile(root: root, command: nil, existed: true)
        }
        guard let command = rawCommand as? String else { throw Failure.installFailed }
        return SettingsFile(root: root, command: command, existed: true)
    }

    private static func installHelper(from source: URL, to destination: URL) throws {
        let files = FileManager.default
        do {
            try Data(contentsOf: source).write(to: destination, options: .atomic)
            try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: destination.path)
        } catch {
            throw Failure.installFailed
        }
    }

    private static func statusCommand(helperURL: URL, previous: String?) -> String {
        let quoted = shellQuote(helperURL.path)
        guard let previous, !previous.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "\(quoted) --claude-statusline"
        }
        if isBridgeCommand(previous, helperURL: helperURL) { return previous }
        return "codexpeek_input=$(cat; printf x); codexpeek_input=${codexpeek_input%x}; printf '%s' \"$codexpeek_input\" | \(quoted) --claude-statusline --quiet; printf '%s' \"$codexpeek_input\" | (\n\(previous)\n)"
    }

    private static func isBridgeCommand(_ command: String, helperURL: URL) -> Bool {
        let helper = shellQuote(helperURL.path) + " --claude-statusline"
        return command == helper || command.hasPrefix("codexpeek_input=$(cat; printf x); codexpeek_input=${codexpeek_input%x}; printf '%s' \"$codexpeek_input\" | " + helper + " --quiet;")
    }

    private static func shellQuote(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
