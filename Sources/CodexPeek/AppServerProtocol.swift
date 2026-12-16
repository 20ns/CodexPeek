import Foundation

struct AppServerRateLimitsResponse: Decodable {
    let rateLimits: AppServerRateLimitSnapshot
    let rateLimitsByLimitId: [String: AppServerRateLimitSnapshot]?
}

struct AppServerRateLimitSnapshot: Decodable, Equatable {
    let limitId: String?
    let limitName: String?
    let primary: AppServerRateLimitWindow?
    let secondary: AppServerRateLimitWindow?
    let planType: CodexPlanType?
}

struct AppServerRateLimitWindow: Decodable, Equatable {
    let usedPercent: Int
    let windowDurationMins: Int?
    let resetsAt: Int64?

    private enum CodingKeys: String, CodingKey {
        case usedPercent
        case windowDurationMins
        case resetsAt
    }

    init(usedPercent: Int, windowDurationMins: Int?, resetsAt: Int64?) {
        self.usedPercent = usedPercent
        self.windowDurationMins = windowDurationMins
        self.resetsAt = resetsAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        usedPercent = try Self.decodePercent(from: container, forKey: .usedPercent)
        windowDurationMins = try container.decodeIfPresent(Int.self, forKey: .windowDurationMins)
        resetsAt = try container.decodeIfPresent(Int64.self, forKey: .resetsAt)
    }

    private static func decodePercent(
        from container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) throws -> Int {
        if let value = try? container.decode(Int.self, forKey: key) {
            return clampedPercent(value)
        }

        let value = try container.decode(Double.self, forKey: key)
        guard value.isFinite else {
            throw DecodingError.dataCorruptedError(forKey: key, in: container, debugDescription: "Usage percentage must be finite")
        }
        return Int(max(0, min(100, value)).rounded())
    }

    private static func clampedPercent(_ value: Int) -> Int {
        max(0, min(100, value))
    }
}

struct AppServerAccountReadResponse: Decodable {
    let account: AppServerAccount?
    let requiresOpenaiAuth: Bool

    private enum CodingKeys: String, CodingKey {
        case account
        case requiresOpenaiAuth
    }

    init(account: AppServerAccount?, requiresOpenaiAuth: Bool) {
        self.account = account
        self.requiresOpenaiAuth = requiresOpenaiAuth
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        account = try container.decodeIfPresent(AppServerAccount.self, forKey: .account)
        requiresOpenaiAuth = try container.decodeIfPresent(Bool.self, forKey: .requiresOpenaiAuth) ?? false
    }
}

enum AppServerAccount: Decodable, Equatable {
    case apiKey
    case chatgpt(email: String, planType: CodexPlanType)
    case unknown

    private enum CodingKeys: String, CodingKey {
        case type
        case email
        case planType
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)

        switch type {
        case "apiKey":
            self = .apiKey
        case "chatgpt":
            guard let email = try container.decodeIfPresent(String.self, forKey: .email) else {
                self = .unknown
                return
            }
            let planType = try container.decodeIfPresent(CodexPlanType.self, forKey: .planType) ?? .unknown
            self = .chatgpt(email: email, planType: planType)
        default:
            self = .unknown
        }
    }
}

struct AppServerResponseIdentifier: Decodable {
    let id: Int?
}

/// The initialize result is never read, so any shape is accepted.
struct AppServerInitializeResponse: Decodable {}

struct AppServerTypedEnvelope<Result: Decodable>: Decodable {
    let id: Int
    let result: Result?
    let error: AppServerErrorPayload?
}

struct AppServerErrorPayload: Decodable {
    let message: String
}

enum AppServerLineParser {
    static func decodeIdentifier(from line: String) throws -> AppServerResponseIdentifier {
        try JSONDecoder().decode(AppServerResponseIdentifier.self, from: Data(line.utf8))
    }

    static func decode<Result: Decodable>(_ type: Result.Type, from line: String) throws -> AppServerTypedEnvelope<Result> {
        try JSONDecoder().decode(AppServerTypedEnvelope<Result>.self, from: Data(line.utf8))
    }
}

enum RateLimitBucketClassifier {
    static func isSpark(limitID: String?, limitName: String?) -> Bool {
        if limitID == "codex_bengalfox" {
            return true
        }
        let idLower = limitID?.localizedLowercase ?? ""
        let nameLower = limitName?.localizedLowercase ?? ""
        return idLower.contains("spark") || nameLower.contains("spark")
    }

    static func isCodex(limitID: String?, limitName: String?) -> Bool {
        if isSpark(limitID: limitID, limitName: limitName) {
            return false
        }
        guard limitID != nil || limitName != nil else {
            return true
        }
        if limitID == "codex" {
            return true
        }
        let idLower = limitID?.localizedLowercase ?? ""
        let nameLower = limitName?.localizedLowercase ?? ""
        return idLower.contains("codex") || nameLower.contains("codex")
    }
}

enum AppServerRateLimitSelector {
    static func selectCodexSnapshot(from response: AppServerRateLimitsResponse) -> AppServerRateLimitSnapshot {
        guard let buckets = response.rateLimitsByLimitId else {
            return response.rateLimits
        }

        if let codex = buckets["codex"] {
            return codex
        }

        return buckets.values.first { snapshot in
            RateLimitBucketClassifier.isCodex(limitID: snapshot.limitId, limitName: snapshot.limitName)
        } ?? response.rateLimits
    }

    static func selectSparkSnapshot(from response: AppServerRateLimitsResponse) -> AppServerRateLimitSnapshot? {
        guard let rateLimitsByLimitId = response.rateLimitsByLimitId else {
            return nil
        }

        if let knownSparkSnapshot = rateLimitsByLimitId["codex_bengalfox"] {
            return knownSparkSnapshot
        }

        return rateLimitsByLimitId.values.first { snapshot in
            RateLimitBucketClassifier.isSpark(limitID: snapshot.limitId, limitName: snapshot.limitName)
        }
    }
}

enum AppServerRequestBuilder {
    static func initializeData() throws -> Data {
        try lineData(for: InitializeRequest())
    }

    static func initializedData() throws -> Data {
        try lineData(for: InitializedNotification())
    }

    static func accountReadData() throws -> Data {
        try lineData(for: AccountReadRequest())
    }

    static func rateLimitsReadData() throws -> Data {
        try lineData(for: AccountRateLimitsReadRequest())
    }

    private static func lineData<T: Encodable>(for request: T) throws -> Data {
        let encoder = JSONEncoder()
        var data = try encoder.encode(request)
        data.append(0x0A)
        return data
    }
}

private struct InitializeRequest: Encodable {
    let method = "initialize"
    let id = 1
    let params = InitializeParams(
        clientInfo: ClientInfo(name: "CodexPeek", version: "0.1.0"),
        capabilities: nil
    )
}

private struct InitializeParams: Encodable {
    let clientInfo: ClientInfo
    let capabilities: [String: String]?
}

private struct ClientInfo: Encodable {
    let name: String
    let version: String
}

private struct InitializedNotification: Encodable {
    let method = "initialized"
}

private struct AccountReadRequest: Encodable {
    let method = "account/read"
    let id = 2
    let params = EmptyObject()
}

private struct AccountRateLimitsReadRequest: Encodable {
    let method = "account/rateLimits/read"
    let id = 3
    let params = EmptyObject()
}

private struct EmptyObject: Encodable {}
