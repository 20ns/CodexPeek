import Foundation

final class CodexDesktopAuthStore: @unchecked Sendable {
    private static let uncertainOwnerProfileID = "__codexpeek_uncertain_owner__"

    private let fileManager: FileManager
    private let systemHomeURL: URL
    private let defaultSnapshotURL: URL
    private let ownerStateURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(
        fileManager: FileManager = .default,
        systemHomeURL: URL = URL(fileURLWithPath: NSString(string: "~/.codex").expandingTildeInPath),
        defaultSnapshotURL: URL = AccountProfileStore.defaultManagedProfilesRootURL()
            .appendingPathComponent("default", isDirectory: true)
            .appendingPathComponent("auth.json"),
        ownerStateURL: URL = AccountProfileStore.baseSupportURL()
            .appendingPathComponent("desktop-auth-owner.json")
    ) {
        self.fileManager = fileManager
        self.systemHomeURL = systemHomeURL
        self.defaultSnapshotURL = defaultSnapshotURL
        self.ownerStateURL = ownerStateURL
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }

    func bootstrapDefaultSnapshotIfNeeded() throws {
        guard !fileManager.fileExists(atPath: defaultSnapshotURL.path) else {
            return
        }

        _ = try syncAuthIfNeeded(from: systemAuthURL, to: defaultSnapshotURL)
    }

    func syncDefaultSnapshotFromSystemAuth() throws {
        _ = try syncAuthIfNeeded(from: systemAuthURL, to: defaultSnapshotURL)
    }

    func shouldSyncDefaultSnapshotFromSystemAuth(among profiles: [AccountProfile]) throws -> Bool {
        try shouldSyncDefaultFromCurrentSystemAuth(among: profiles)
    }

    func accountInfoURL(for profile: AccountProfile, among profiles: [AccountProfile]) throws -> URL {
        let ownerProfileID = try currentOwnerProfileID(among: profiles)

        switch profile.kind {
        case .managed:
            if ownerProfileID == profile.id, fileManager.fileExists(atPath: systemAuthURL.path) {
                return systemAuthURL
            }
            return profile.authURL
        case .systemDefault:
            if ownerProfileID != AccountProfileStore.defaultProfileID,
               fileManager.fileExists(atPath: defaultSnapshotURL.path) {
                return defaultSnapshotURL
            }
            return systemAuthURL
        }
    }

    func reconcileSystemAuth(among profiles: [AccountProfile]) throws {
        let ownerProfileID = try loadOwnerProfileID()
        if let ownerProfileID,
           ownerProfileID != AccountProfileStore.defaultProfileID,
           let owner = profiles.first(where: { $0.id == ownerProfileID && $0.kind == .managed }),
           fileManager.fileExists(atPath: systemAuthURL.path) {
            if try systemAuthBelongs(to: owner) {
                // Both copies can be refreshed (Desktop writes the system one, our app-server the managed one): newest wins.
                if lastRefresh(of: owner.authURL) > lastRefresh(of: systemAuthURL) {
                    _ = try syncAuthIfNeeded(from: owner.authURL, to: systemAuthURL)
                } else {
                    _ = try syncAuthIfNeeded(from: systemAuthURL, to: owner.authURL)
                }
            }
            return
        }

        if let ownerProfileID,
           ownerProfileID != AccountProfileStore.defaultProfileID {
            if let inferredOwnerID = try managedProfileIDMatchingSystemAuth(in: profiles) {
                try saveOwnerProfileID(inferredOwnerID)
            }
            return
        }

        if try shouldSyncDefaultFromCurrentSystemAuth(among: profiles) {
            try syncDefaultSnapshotFromSystemAuth()
        }
    }

    func prepareSystemAuth(for profile: AccountProfile, among profiles: [AccountProfile] = []) throws -> Bool {
        if !profiles.isEmpty {
            try reconcileSystemAuth(among: profiles)
        }

        switch profile.kind {
        case .systemDefault:
            guard fileManager.fileExists(atPath: defaultSnapshotURL.path) else {
                throw CodexUsageError.invalidResponse("Default account is not signed in")
            }
            let changed = try syncAuthIfNeeded(from: defaultSnapshotURL, to: systemAuthURL, backUpUnknownAmong: profiles)
            try saveOwnerProfileID(profile.id)
            return changed
        case .managed:
            guard fileManager.fileExists(atPath: profile.authURL.path) else {
                throw CodexUsageError.invalidResponse("Selected account is not signed in")
            }
            if try shouldSyncDefaultFromCurrentSystemAuth(among: profiles) {
                try syncDefaultSnapshotFromSystemAuth()
            }
            let changed = try syncAuthIfNeeded(from: profile.authURL, to: systemAuthURL, backUpUnknownAmong: profiles)
            try saveOwnerProfileID(profile.id)
            return changed
        }
    }

    func restoreDefaultIfSystemAuthOwned(by profile: AccountProfile, among profiles: [AccountProfile]) throws -> Bool {
        guard try currentOwnerProfileID(among: profiles) == profile.id else {
            return false
        }

        return try prepareSystemAuth(
            for: AccountProfileStore.defaultProfile(),
            among: profiles
        )
    }

    func clearOwnerIfNeeded(for profile: AccountProfile, among profiles: [AccountProfile]) throws {
        if try currentOwnerProfileID(among: profiles) == profile.id {
            try saveOwnerProfileID(AccountProfileStore.defaultProfileID)
        }
    }

    func clearPersistedAuth(for profile: AccountProfile, among profiles: [AccountProfile]) throws {
        switch profile.kind {
        case .systemDefault:
            try removeFileIfExists(at: defaultSnapshotURL)
            try saveOwnerProfileID(AccountProfileStore.defaultProfileID)
        case .managed:
            if try currentOwnerProfileID(among: profiles) == profile.id {
                _ = try restoreDefaultIfSystemAuthOwned(by: profile, among: profiles)
            }
            try removeFileIfExists(at: profile.authURL)
        }
    }

    private var systemAuthURL: URL {
        systemHomeURL.appendingPathComponent("auth.json")
    }

    private func shouldSyncDefaultFromCurrentSystemAuth(among profiles: [AccountProfile]) throws -> Bool {
        guard fileManager.fileExists(atPath: systemAuthURL.path) else {
            return false
        }

        if let ownerProfileID = try loadOwnerProfileID(),
           ownerProfileID != AccountProfileStore.defaultProfileID {
            return false
        }

        return try managedProfileIDMatchingSystemAuth(in: profiles) == nil
    }

    private func currentOwnerProfileID(among profiles: [AccountProfile]) throws -> String {
        if let ownerProfileID = try loadOwnerProfileID() {
            return ownerProfileID
        }

        if let managedProfileID = try managedProfileIDMatchingSystemAuth(in: profiles) {
            return managedProfileID
        }

        return AccountProfileStore.defaultProfileID
    }

    private func managedProfileIDMatchingSystemAuth(in profiles: [AccountProfile]) throws -> String? {
        guard fileManager.fileExists(atPath: systemAuthURL.path) else {
            return nil
        }

        let systemAuthData = try Data(contentsOf: systemAuthURL)
        for profile in profiles where profile.kind == .managed {
            guard fileManager.fileExists(atPath: profile.authURL.path) else {
                continue
            }

            let managedAuthData = try Data(contentsOf: profile.authURL)
            if managedAuthData == systemAuthData {
                return profile.id
            }
        }

        let systemSnapshot = try? AuthJSONAccountInfoSource(authURL: systemAuthURL, fileManager: fileManager).loadAccountSnapshot()
        guard let systemSnapshot, systemSnapshot.isSignedIn else {
            return nil
        }

        for profile in profiles where profile.kind == .managed {
            let managedSnapshot = try? AuthJSONAccountInfoSource(authURL: profile.authURL, fileManager: fileManager).loadAccountSnapshot()
            if managedSnapshot?.matchesIdentity(of: systemSnapshot) == true {
                return profile.id
            }
        }

        return nil
    }

    private func systemAuthBelongs(to profile: AccountProfile) throws -> Bool {
        guard fileManager.fileExists(atPath: profile.authURL.path) else {
            return false
        }

        let systemAuthData = try Data(contentsOf: systemAuthURL)
        let profileAuthData = try Data(contentsOf: profile.authURL)
        if systemAuthData == profileAuthData {
            return true
        }

        let systemSnapshot = try? AuthJSONAccountInfoSource(authURL: systemAuthURL, fileManager: fileManager).loadAccountSnapshot()
        let profileSnapshot = try? AuthJSONAccountInfoSource(authURL: profile.authURL, fileManager: fileManager).loadAccountSnapshot()
        return systemSnapshot?.matchesIdentity(of: profileSnapshot ?? .empty) == true
    }

    private func loadOwnerProfileID() throws -> String? {
        guard fileManager.fileExists(atPath: ownerStateURL.path) else {
            return nil
        }

        do {
            let data = try Data(contentsOf: ownerStateURL)
            return try decoder.decode(DesktopAuthOwnerState.self, from: data).profileID
        } catch {
            try quarantineCorruptFile(at: ownerStateURL)
            try saveOwnerProfileID(Self.uncertainOwnerProfileID)
            return Self.uncertainOwnerProfileID
        }
    }

    private func saveOwnerProfileID(_ profileID: String) throws {
        try createPrivateDirectory(at: ownerStateURL.deletingLastPathComponent())

        let data = try encoder.encode(DesktopAuthOwnerState(profileID: profileID))
        try writePrivate(data, to: ownerStateURL)
    }

    /// When `profiles` is given, `destinationURL` is the live ~/.codex/auth.json: a login that belongs to no
    /// known profile (e.g. `codex login` run outside the app) is backed up before it is replaced.
    private func syncAuthIfNeeded(
        from sourceURL: URL,
        to destinationURL: URL,
        backUpUnknownAmong profiles: [AccountProfile]? = nil
    ) throws -> Bool {
        let sourceExists = fileManager.fileExists(atPath: sourceURL.path)
        let destinationExists = fileManager.fileExists(atPath: destinationURL.path)

        guard sourceExists else {
            return false
        }

        let sourceData = try Data(contentsOf: sourceURL)
        if destinationExists {
            let destinationData = try Data(contentsOf: destinationURL)
            if destinationData == sourceData {
                return false
            }
            if let profiles {
                try backUpIfUnknown(destinationData, among: profiles)
            }
        }

        try createPrivateDirectory(at: destinationURL.deletingLastPathComponent())
        try writePrivate(sourceData, to: destinationURL)
        return true
    }

    private func backUpIfUnknown(_ authData: Data, among profiles: [AccountProfile]) throws {
        let account = try? AuthJSONAccountInfoSource(authURL: systemAuthURL, fileManager: fileManager).loadAccountSnapshot()
        let knownURLs = [defaultSnapshotURL] + profiles.filter { $0.kind == .managed }.map(\.authURL)
        for url in knownURLs {
            guard let knownData = try? Data(contentsOf: url) else { continue }
            if knownData == authData { return }
            let known = try? AuthJSONAccountInfoSource(authURL: url, fileManager: fileManager).loadAccountSnapshot()
            if let account, let known, account.matchesIdentity(of: known) { return }
        }

        let backupURL = systemAuthURL.deletingLastPathComponent()
            .appendingPathComponent("auth.json.bak-\(Int(Date().timeIntervalSince1970))")
        try writePrivate(authData, to: backupURL)
    }

    private func lastRefresh(of url: URL) -> Date {
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = object["last_refresh"] as? String else {
            return .distantPast
        }
        return Formatters.parseISO8601(text) ?? .distantPast
    }

    /// Creates the file at 0600 from the start (no world-readable window), then renames it into place.
    private func writePrivate(_ data: Data, to url: URL) throws {
        let temporaryURL = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString)")
        guard fileManager.createFile(atPath: temporaryURL.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        guard rename(temporaryURL.path, url.path) == 0 else {
            let code = errno
            try? fileManager.removeItem(at: temporaryURL)
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
    }

    private func createPrivateDirectory(at url: URL) throws {
        try fileManager.createDirectory(
            at: url,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try? fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
    }

    private func removeFileIfExists(at url: URL) throws {
        if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
    }

    private func quarantineCorruptFile(at url: URL) throws {
        guard fileManager.fileExists(atPath: url.path) else {
            return
        }

        let quarantineURL = url.deletingLastPathComponent()
            .appendingPathComponent("\(url.lastPathComponent).bad-\(Int(Date().timeIntervalSince1970))")
        try? fileManager.removeItem(at: quarantineURL)
        try fileManager.moveItem(at: url, to: quarantineURL)
    }
}

private struct DesktopAuthOwnerState: Codable {
    var profileID: String
}
