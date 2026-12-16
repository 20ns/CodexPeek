import Foundation

struct TokenUsageHistory: Codable, Equatable {
    var buckets: [TokenUsageBucket]
    /// Codex `.jsonl.zst` logs left out because zstd is not installed.
    var skippedCompressedLogs: Int? = nil
}

struct TokenUsageBucket: Codable, Equatable {
    var startedAt: Date
    var model: String
    var serviceTier: String? = nil
    var usesChatGPTCredits: Bool? = nil
    var isLongContext: Bool? = nil
    var usage: TokenUsagePayload
    var inferenceGeo: String? = nil
}

struct PlanUsageSample: Codable, Equatable {
    var recordedAt: Date
    var primaryPercent: Int?
    var secondaryPercent: Int?
    var primaryResetsAt: Date?
    var secondaryResetsAt: Date?
}

struct PlanUsageHistory: Codable, Equatable {
    var samples: [PlanUsageSample] = []
}

/// Main-thread use only: keeps samples in memory and writes them on a background queue.
final class PlanUsageHistoryStore: @unchecked Sendable {
    private let fileURL: URL
    private let fileManager: FileManager
    private let decoder = JSONDecoder()
    private let writer = DispatchQueue(label: "CodexPeek.PlanUsageHistoryStore", qos: .utility)
    private var cached: PlanUsageHistory?

    init(fileURL: URL, fileManager: FileManager = .default) {
        self.fileURL = fileURL
        self.fileManager = fileManager
    }

    func load() -> PlanUsageHistory {
        if let cached { return cached }
        let loaded = (try? Data(contentsOf: fileURL)).flatMap { try? decoder.decode(PlanUsageHistory.self, from: $0) }
        if loaded == nil, fileManager.fileExists(atPath: fileURL.path) {
            // Never overwrite 180 days of samples we could not read; keep the file for recovery.
            let aside = fileURL.appendingPathExtension("unreadable")
            try? fileManager.removeItem(at: aside)
            try? fileManager.moveItem(at: fileURL, to: aside)
        }
        let history = loaded ?? PlanUsageHistory()
        cached = history
        return history
    }

    @discardableResult
    func record(_ snapshot: CodexUsageSnapshot, at date: Date = Date()) -> PlanUsageHistory {
        var history = load()
        let sample = PlanUsageSample(
            recordedAt: date,
            primaryPercent: snapshot.sessionWindow?.usedPercent,
            secondaryPercent: snapshot.weeklyWindow?.usedPercent,
            primaryResetsAt: snapshot.sessionWindow?.resetsAt,
            secondaryResetsAt: snapshot.weeklyWindow?.resetsAt
        )

        if let last = history.samples.last,
           last.primaryPercent == sample.primaryPercent,
           last.secondaryPercent == sample.secondaryPercent,
           last.primaryResetsAt == sample.primaryResetsAt,
           last.secondaryResetsAt == sample.secondaryResetsAt,
           date.timeIntervalSince(last.recordedAt) < 60 * 60 {
            return history
        }

        let cutoff = date.addingTimeInterval(-180 * 24 * 60 * 60)
        history.samples = history.samples.filter { $0.recordedAt >= cutoff }
        history.samples.append(sample)
        cached = history
        let saved = history
        writer.async { [self] in
            try? fileManager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? JSONEncoder().encode(saved).write(to: fileURL, options: .atomic)
        }
        return history
    }

    static func defaultURL(profileID: String) -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CodexPeek", isDirectory: true)
            .appendingPathComponent("UsageHistory", isDirectory: true)
            .appendingPathComponent("\(profileID).json")
    }
}

struct DailyTokenUsage {
    let day: Date
    var byModel: [String: TokenUsagePayload]
    var costByModel: [String: Decimal]
    var unpricedModels: Set<String>
    var cacheSavings: Decimal
    var priorityTokensByModel: [String: Int]
    var fastTokensByModel: [String: Int]

    var totalTokens: Int {
        byModel.values.reduce(0) { $0 + $1.totalTokens }
    }
}

struct AllowanceYieldSample {
    let resetAt: Date
    let tokensPerPoint: Double
    let observedPoints: Int
}

struct AllowanceYieldComparison {
    let current: AllowanceYieldSample?
    let previous: AllowanceYieldSample?

    var changePercent: Int? {
        guard let current, let previous, previous.tokensPerPoint > 0 else { return nil }
        return Int((((current.tokensPerPoint / previous.tokensPerPoint) - 1) * 100).rounded())
    }
}

struct SubscriptionModelValue: Equatable {
    let model: String
    let usage: TokenUsagePayload
    let cost: Decimal?
    let hasUnpricedUsage: Bool
}

struct SubscriptionValueReport {
    let days: Int
    let planType: CodexPlanType
    let listPriceUSD: Decimal?
    let proratedSeatCost: Decimal?
    let apiEquivalentSpend: Decimal
    let cacheRebate: Decimal
    let openMarketMultiple: Double?
    let breakEvenDay: Date?
    let breakEvenDayIndex: Int?
    let dollarsPerAllowancePoint: Decimal?
    let reasoningTaxUSD: Decimal?
    let contextCostUSD: Decimal
    let generationCostUSD: Decimal
    let creditModeSharePercent: Int?
    let hasUnpricedUsage: Bool
    let models: [SubscriptionModelValue]
    let daily: [DailyTokenUsage]
}

enum UsageHistoryAnalytics {
    static func dailyUsage(
        from buckets: [TokenUsageBucket],
        days: Int,
        now: Date = Date(),
        calendar: Calendar = .current,
        catalog: TokenPricingCatalog = .standard
    ) -> [DailyTokenUsage] {
        let today = calendar.startOfDay(for: now)
        let firstDay = calendar.date(byAdding: .day, value: 1 - days, to: today) ?? today
        var totals: [Date: [String: TokenUsagePayload]] = [:]
        var costs: [Date: [String: Decimal]] = [:]
        var unpriced: [Date: Set<String>] = [:]
        var savings: [Date: Decimal] = [:]
        var priorityTokens: [Date: [String: Int]] = [:]
        var fastTokens: [Date: [String: Int]] = [:]

        for bucket in buckets where bucket.startedAt >= firstDay && bucket.startedAt <= now {
            let day = calendar.startOfDay(for: bucket.startedAt)
            let model = catalog.modelID(for: bucket.model)
            totals[day, default: [:]][model, default: .zero].add(bucket.usage)
            if let cost = catalog.estimateCost(for: bucket) {
                costs[day, default: [:]][model, default: 0] += cost.total
            } else {
                unpriced[day, default: []].insert(model)
            }
            savings[day, default: 0] += catalog.estimateCacheSavings(
                for: bucket.model,
                usage: bucket.usage,
                serviceTier: bucket.serviceTier,
                isLongContext: bucket.isLongContext == true,
                inferenceGeo: bucket.inferenceGeo,
                at: bucket.startedAt
            ) ?? 0
            if TokenPricingCatalog.isFastTier(bucket.serviceTier) {
                priorityTokens[day, default: [:]][model, default: 0] += bucket.usage.totalTokens
                if bucket.usesChatGPTCredits == true {
                    fastTokens[day, default: [:]][model, default: 0] += bucket.usage.totalTokens
                }
            }
        }

        return (0..<days).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: firstDay) else { return nil }
            return DailyTokenUsage(
                day: day,
                byModel: totals[day] ?? [:],
                costByModel: costs[day] ?? [:],
                unpricedModels: unpriced[day] ?? [],
                cacheSavings: savings[day] ?? 0,
                priorityTokensByModel: priorityTokens[day] ?? [:],
                fastTokensByModel: fastTokens[day] ?? [:]
            )
        }
    }

    static func allowanceYield(
        from buckets: [TokenUsageBucket],
        history: PlanUsageHistory
    ) -> AllowanceYieldComparison {
        let samples = Dictionary(grouping: history.samples.compactMap { sample -> (Date, PlanUsageSample)? in
            guard let reset = sample.secondaryResetsAt, sample.secondaryPercent != nil else { return nil }
            return (reset, sample)
        }, by: \.0)
        .compactMap { reset, pairs -> AllowanceYieldSample? in
            let ordered = pairs.map(\.1).sorted { $0.recordedAt < $1.recordedAt }
            guard let first = ordered.first, let last = ordered.last,
                  let firstPercent = first.secondaryPercent, let lastPercent = last.secondaryPercent else {
                return nil
            }
            let points = lastPercent - firstPercent
            guard points >= 2 else { return nil }
            let tokens = buckets.lazy
                .filter {
                    $0.startedAt >= first.recordedAt &&
                    $0.startedAt <= last.recordedAt &&
                    $0.usesChatGPTCredits != false
                }
                .reduce(0) { $0 + $1.usage.totalTokens }
            guard tokens > 0 else { return nil }
            return AllowanceYieldSample(
                resetAt: reset,
                tokensPerPoint: Double(tokens) / Double(points),
                observedPoints: points
            )
        }
        .sorted { $0.resetAt > $1.resetAt }
        return AllowanceYieldComparison(current: samples.first, previous: samples.dropFirst().first)
    }

    static func modelTotals(from days: [DailyTokenUsage]) -> [SubscriptionModelValue] {
        var totals: [String: TokenUsagePayload] = [:]
        var costs: [String: Decimal] = [:]
        var unpriced = Set<String>()
        for day in days {
            for (model, usage) in day.byModel {
                totals[model, default: .zero].add(usage)
            }
            for (model, cost) in day.costByModel {
                costs[model, default: 0] += cost
            }
            unpriced.formUnion(day.unpricedModels)
        }
        return totals.map { model, usage in
            SubscriptionModelValue(model: model, usage: usage, cost: costs[model], hasUnpricedUsage: unpriced.contains(model))
        }.sorted { $0.usage.totalTokens > $1.usage.totalTokens }
    }

    static func availableHistoryDays(
        from buckets: [TokenUsageBucket],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Int {
        guard let earliest = buckets.map(\.startedAt).min() else { return 1 }
        let today = calendar.startOfDay(for: now)
        let start = calendar.startOfDay(for: earliest)
        let span = (calendar.dateComponents([.day], from: start, to: today).day ?? 0) + 1
        return max(span, 1)
    }

    static func subscriptionValue(
        from buckets: [TokenUsageBucket],
        days: Int,
        planType: CodexPlanType,
        allowance: AllowanceYieldComparison,
        now: Date = Date(),
        calendar: Calendar = .current,
        catalog: TokenPricingCatalog = .standard
    ) -> SubscriptionValueReport {
        let daily = dailyUsage(from: buckets, days: days, now: now, calendar: calendar, catalog: catalog)
        let today = calendar.startOfDay(for: now)
        let firstDay = calendar.date(byAdding: .day, value: 1 - days, to: today) ?? today

        var spend: Decimal = 0
        var cacheRebate: Decimal = 0
        var contextCost: Decimal = 0
        var generationCost: Decimal = 0
        var reasoningCost: Decimal = 0
        var totalTokens = 0
        var creditTokens = 0
        var hasUnpriced = false
        var rangeUsage = TokenUsagePayload.zero

        for day in daily {
            spend += day.costByModel.values.reduce(Decimal(0), +)
            cacheRebate += day.cacheSavings
            if !day.unpricedModels.isEmpty { hasUnpriced = true }
            for usage in day.byModel.values {
                rangeUsage.add(usage)
                totalTokens += usage.totalTokens
            }
        }

        for bucket in buckets where bucket.startedAt >= firstDay && bucket.startedAt <= now {
            if bucket.usesChatGPTCredits == true {
                creditTokens += bucket.usage.totalTokens
            }
            if let cost = catalog.estimateCost(for: bucket) {
                contextCost += cost.uncachedInput + cost.cachedInput
                generationCost += cost.output
                if bucket.usage.outputTokens > 0 {
                    reasoningCost += cost.output * Decimal(bucket.usage.reasoningOutputTokens) / Decimal(bucket.usage.outputTokens)
                }
            } else {
                hasUnpriced = true
            }
        }

        let listPrice = planType.listPriceUSD
        let prorated: Decimal? = listPrice.map { $0 * Decimal(days) / Decimal(30) }

        var cumulative: Decimal = 0
        var breakEvenDay: Date?
        var breakEvenIndex: Int?
        if let prorated, prorated > 0 {
            for (index, day) in daily.enumerated() {
                cumulative += day.costByModel.values.reduce(Decimal(0), +)
                if cumulative >= prorated {
                    breakEvenDay = day.day
                    breakEvenIndex = index + 1
                    break
                }
            }
        }

        let multiple: Double? = {
            guard let prorated, prorated > 0 else { return nil }
            let ratio = spend / prorated
            return NSDecimalNumber(decimal: ratio).doubleValue
        }()

        let dollarsPerPoint: Decimal? = {
            guard let tokensPerPoint = allowance.current?.tokensPerPoint, tokensPerPoint > 0, totalTokens > 0, spend > 0 else {
                return nil
            }
            return spend / Decimal(totalTokens) * Decimal(tokensPerPoint)
        }()

        let reasoningTax: Decimal? = {
            guard rangeUsage.outputTokens > 0, generationCost > 0 else { return nil }
            return reasoningCost
        }()

        let creditShare: Int? = totalTokens > 0
            ? Int((Double(creditTokens) / Double(totalTokens) * 100).rounded())
            : nil

        return SubscriptionValueReport(
            days: days,
            planType: planType,
            listPriceUSD: listPrice,
            proratedSeatCost: prorated,
            apiEquivalentSpend: spend,
            cacheRebate: cacheRebate,
            openMarketMultiple: multiple,
            breakEvenDay: breakEvenDay,
            breakEvenDayIndex: breakEvenIndex,
            dollarsPerAllowancePoint: dollarsPerPoint,
            reasoningTaxUSD: reasoningTax,
            contextCostUSD: contextCost,
            generationCostUSD: generationCost,
            creditModeSharePercent: creditShare,
            hasUnpricedUsage: hasUnpriced,
            models: modelTotals(from: daily),
            daily: daily
        )
    }
}
