import Foundation

public enum BreakOutcomeKind: String, Codable, Sendable {
    case completed
    case snoozed
    case skipped
    case swappedAnother
}

public enum TimeOfDayBucket: String, Codable, CaseIterable, Sendable {
    case morning
    case midday
    case afternoon
    case evening

    public static func from(hour: Int) -> TimeOfDayBucket {
        let clamped = max(0, min(23, hour))
        switch clamped {
        case 5..<12: return .morning
        case 12..<15: return .midday
        case 15..<18: return .afternoon
        default: return .evening
        }
    }

    public var displayName: String {
        switch self {
        case .morning: return "Morning"
        case .midday: return "Midday"
        case .afternoon: return "Afternoon"
        case .evening: return "Evening"
        }
    }
}

public struct BanditContextKey: Hashable, Codable, Sendable {
    public let timeBucket: TimeOfDayBucket
    public let workCategory: WorkAppCategory
    public let eventLoad: EventLoad

    public init(timeBucket: TimeOfDayBucket, workCategory: WorkAppCategory, eventLoad: EventLoad) {
        self.timeBucket = timeBucket
        self.workCategory = workCategory
        self.eventLoad = eventLoad
    }

    public init(hour: Int, workCategory: WorkAppCategory, eventLoad: EventLoad) {
        self.timeBucket = TimeOfDayBucket.from(hour: hour)
        self.workCategory = workCategory
        self.eventLoad = eventLoad
    }

    public var rawKey: String {
        "\(timeBucket.rawValue)|\(workCategory.rawValue)|\(eventLoad.rawValue)"
    }

    public init?(rawKey: String) {
        let parts = rawKey.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let time = TimeOfDayBucket(rawValue: String(parts[0])),
              let work = WorkAppCategory(rawValue: String(parts[1])),
              let load = EventLoad(rawValue: String(parts[2])) else {
            return nil
        }
        self.timeBucket = time
        self.workCategory = work
        self.eventLoad = load
    }

    public var displayLabel: String {
        var parts = [timeBucket.displayName]
        if workCategory != .other {
            parts.append(workCategory.displayName)
        }
        switch eventLoad {
        case .highFocus:
            parts.append("Deep Focus")
        case .light:
            parts.append("Light Load")
        case .standard:
            break
        }
        return parts.joined(separator: " · ")
    }
}

/// Beta-Bernoulli arm used by the on-device contextual bandit for both pacing acceptance and body-region selection.
public struct ContextualBanditArm: Codable, Equatable, Sendable {
    public var alpha: Double
    public var beta: Double
    public var observations: Int

    /// Optimistic Beta(2, 1) prior encourages gentle exploration before enough outcomes accumulate.
    public init(alpha: Double = 2.0, beta: Double = 1.0, observations: Int = 0) {
        self.alpha = max(0.1, alpha)
        self.beta = max(0.1, beta)
        self.observations = max(0, observations)
    }

    public var mean: Double {
        let denom = alpha + beta
        guard denom > 0 else { return 0.5 }
        return alpha / denom
    }

    public mutating func update(reward: Double, weight: Double = 1.0) {
        let clampedReward = min(1.0, max(0.0, reward))
        let clampedWeight = max(0.05, weight)

        // Apply gentle exponential forgetting once mature so the bandit adapts to changing routines.
        if observations >= 20 {
            let decay = 0.96
            alpha = max(0.5, alpha * decay)
            beta = max(0.5, beta * decay)
        }

        alpha += clampedReward * clampedWeight
        beta += (1.0 - clampedReward) * clampedWeight
        observations += 1
    }

    /// Thompson sampling draw from Beta(alpha, beta) via Marsaglia-Tsang Gamma sampling.
    public func sampleThompson<R: RandomNumberGenerator>(using rng: inout R) -> Double {
        let x = Self.sampleGamma(shape: alpha, using: &rng)
        let y = Self.sampleGamma(shape: beta, using: &rng)
        let sum = x + y
        guard sum > 0 else { return mean }
        return x / sum
    }

    private static func sampleGamma<R: RandomNumberGenerator>(shape: Double, using rng: inout R) -> Double {
        let k = max(0.05, shape)
        if k < 1.0 {
            let u = max(1e-12, Double.random(in: 0..<1, using: &rng))
            return sampleGamma(shape: k + 1.0, using: &rng) * pow(u, 1.0 / k)
        }

        let d = k - 1.0 / 3.0
        let c = 1.0 / sqrt(9.0 * d)
        for _ in 0..<64 {
            let z = sampleStandardNormal(using: &rng)
            let vBase = 1.0 + c * z
            guard vBase > 0 else { continue }
            let v = vBase * vBase * vBase
            let u = max(1e-12, Double.random(in: 0..<1, using: &rng))
            if u < 1.0 - 0.0331 * (z * z) * (z * z) {
                return d * v
            }
            if log(u) < 0.5 * z * z + d * (1.0 - v + log(v)) {
                return d * v
            }
        }
        return k
    }

    private static func sampleStandardNormal<R: RandomNumberGenerator>(using rng: inout R) -> Double {
        let u1 = max(1e-12, Double.random(in: 0..<1, using: &rng))
        let u2 = Double.random(in: 0..<1, using: &rng)
        return sqrt(-2.0 * log(u1)) * cos(2.0 * Double.pi * u2)
    }
}

public struct ContextualBanditInsight: Equatable, Sendable, Identifiable {
    public var id: String { contextKey }
    public let contextKey: String
    public let contextLabel: String
    public let acceptanceRate: Double
    public let pacingMultiplier: Double
    public let samples: Int
    public let topRegions: [BodyRegion]

    public init(
        contextKey: String,
        contextLabel: String,
        acceptanceRate: Double,
        pacingMultiplier: Double,
        samples: Int,
        topRegions: [BodyRegion]
    ) {
        self.contextKey = contextKey
        self.contextLabel = contextLabel
        self.acceptanceRate = acceptanceRate
        self.pacingMultiplier = pacingMultiplier
        self.samples = samples
        self.topRegions = topRegions
    }
}

public struct HourAdaptationStats: Codable, Equatable, Sendable {
    public var completions: Int = 0
    public var snoozes: Int = 0
    public var skips: Int = 0
    /// Exponential moving average of acceptance (1.0 = always completes, 0.0 = always snoozes/skips).
    public var emaAcceptance: Double = 0.8

    public var totalSamples: Int {
        completions + snoozes + skips
    }

    public init(completions: Int = 0, snoozes: Int = 0, skips: Int = 0, emaAcceptance: Double = 0.8) {
        self.completions = completions
        self.snoozes = snoozes
        self.skips = skips
        self.emaAcceptance = emaAcceptance
    }
}

public struct HourlyPacingEntry: Equatable, Sendable {
    public let hour: Int
    public let multiplier: Double
    public let acceptance: Double
    public let samples: Int
}

public struct AdaptationProfile: Codable, Equatable, Sendable {
    public var hourlyStats: [Int: HourAdaptationStats] = [:]
    public var exerciseAffinity: [String: Double] = [:]
    public var regionAffinity: [String: Double] = [:]
    public var appCategorySecondsToday: [String: TimeInterval] = [:]
    public var lastTrackedDateKey: String = ""

    public var totalCompletions: Int = 0
    public var totalSnoozes: Int = 0
    public var totalSkips: Int = 0
    public var totalSwaps: Int = 0

    /// Contextual bandit arms keyed by `BanditContextKey.rawKey`.
    public var contextualPacingBandit: [String: ContextualBanditArm] = [:]
    public var contextualRegionBandit: [String: [String: ContextualBanditArm]] = [:]

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case hourlyStats
        case exerciseAffinity
        case regionAffinity
        case appCategorySecondsToday
        case lastTrackedDateKey
        case totalCompletions
        case totalSnoozes
        case totalSkips
        case totalSwaps
        case contextualPacingBandit
        case contextualRegionBandit
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        hourlyStats = try container.decodeIfPresent([Int: HourAdaptationStats].self, forKey: .hourlyStats) ?? [:]
        exerciseAffinity = try container.decodeIfPresent([String: Double].self, forKey: .exerciseAffinity) ?? [:]
        regionAffinity = try container.decodeIfPresent([String: Double].self, forKey: .regionAffinity) ?? [:]
        appCategorySecondsToday = try container.decodeIfPresent([String: TimeInterval].self, forKey: .appCategorySecondsToday) ?? [:]
        lastTrackedDateKey = try container.decodeIfPresent(String.self, forKey: .lastTrackedDateKey) ?? ""
        totalCompletions = try container.decodeIfPresent(Int.self, forKey: .totalCompletions) ?? 0
        totalSnoozes = try container.decodeIfPresent(Int.self, forKey: .totalSnoozes) ?? 0
        totalSkips = try container.decodeIfPresent(Int.self, forKey: .totalSkips) ?? 0
        totalSwaps = try container.decodeIfPresent(Int.self, forKey: .totalSwaps) ?? 0
        contextualPacingBandit = try container.decodeIfPresent([String: ContextualBanditArm].self, forKey: .contextualPacingBandit) ?? [:]
        contextualRegionBandit = try container.decodeIfPresent([String: [String: ContextualBanditArm]].self, forKey: .contextualRegionBandit) ?? [:]
    }

    public mutating func rolloverDayIfNeeded(dateKey: String) {
        if lastTrackedDateKey != dateKey {
            lastTrackedDateKey = dateKey
            appCategorySecondsToday = [:]
        }
    }

    public mutating func recordActiveWork(category: WorkAppCategory, seconds: TimeInterval, dateKey: String) {
        rolloverDayIfNeeded(dateKey: dateKey)
        guard seconds > 0 else { return }
        appCategorySecondsToday[category.rawValue, default: 0] += seconds
    }

    public mutating func recordOutcome(
        _ outcome: BreakOutcomeKind,
        exerciseID: String?,
        bodyRegion: BodyRegion?,
        hour: Int
    ) {
        let clampedHour = max(0, min(23, hour))
        var hourStat = hourlyStats[clampedHour] ?? HourAdaptationStats()
        let alpha = 0.3

        switch outcome {
        case .completed:
            totalCompletions += 1
            hourStat.completions += 1
            hourStat.emaAcceptance = (1 - alpha) * hourStat.emaAcceptance + alpha * 1.0
            if let exerciseID {
                decayAllExerciseAffinities()
                exerciseAffinity[exerciseID, default: 0] = min(4.0, (exerciseAffinity[exerciseID] ?? 0) + 1.0)
            }
            if let bodyRegion {
                regionAffinity[bodyRegion.rawValue, default: 0] = min(4.0, (regionAffinity[bodyRegion.rawValue] ?? 0) + 0.6)
            }

        case .snoozed:
            totalSnoozes += 1
            hourStat.snoozes += 1
            hourStat.emaAcceptance = (1 - alpha) * hourStat.emaAcceptance + alpha * 0.2
            hourlyStats[clampedHour] = hourStat

        case .skipped:
            totalSkips += 1
            hourStat.skips += 1
            hourStat.emaAcceptance = (1 - alpha) * hourStat.emaAcceptance + alpha * 0.0
            if let exerciseID {
                exerciseAffinity[exerciseID, default: 0] = max(-4.0, (exerciseAffinity[exerciseID] ?? 0) - 0.6)
            }

        case .swappedAnother:
            totalSwaps += 1
            if let exerciseID {
                exerciseAffinity[exerciseID, default: 0] = max(-4.0, (exerciseAffinity[exerciseID] ?? 0) - 0.8)
            }
            if let bodyRegion {
                regionAffinity[bodyRegion.rawValue, default: 0] = max(-3.0, (regionAffinity[bodyRegion.rawValue] ?? 0) - 0.35)
            }
        }

        if outcome != .swappedAnother {
            hourlyStats[clampedHour] = hourStat
        }
    }

    /// Context-aware bandit update tracking (time of day × work app category × cognitive event load).
    public mutating func recordContextualOutcome(
        _ outcome: BreakOutcomeKind,
        exerciseID: String?,
        bodyRegion: BodyRegion?,
        hour: Int,
        workCategory: WorkAppCategory,
        eventLoad: EventLoad
    ) {
        recordOutcome(outcome, exerciseID: exerciseID, bodyRegion: bodyRegion, hour: hour)

        let context = BanditContextKey(hour: hour, workCategory: workCategory, eventLoad: eventLoad)
        let key = context.rawKey

        // 1. Update contextual pacing acceptance arm
        if outcome != .swappedAnother {
            var pacingArm = contextualPacingBandit[key] ?? ContextualBanditArm(alpha: 2.4, beta: 0.6, observations: 0)
            switch outcome {
            case .completed:
                pacingArm.update(reward: 1.0, weight: 1.0)
            case .snoozed:
                pacingArm.update(reward: 0.25, weight: 1.0)
            case .skipped:
                pacingArm.update(reward: 0.0, weight: 1.0)
            case .swappedAnother:
                break
            }
            contextualPacingBandit[key] = pacingArm
        }

        // 2. Update contextual body-region arm
        if let bodyRegion, bodyRegion != .eyes {
            var regionArms = contextualRegionBandit[key] ?? [:]
            var arm = regionArms[bodyRegion.rawValue] ?? ContextualBanditArm()
            switch outcome {
            case .completed:
                arm.update(reward: 1.0, weight: 1.0)
            case .swappedAnother:
                arm.update(reward: 0.0, weight: 1.0)
            case .skipped:
                arm.update(reward: 0.15, weight: 0.7)
            case .snoozed:
                arm.update(reward: 0.35, weight: 0.4)
            }
            regionArms[bodyRegion.rawValue] = arm
            contextualRegionBandit[key] = regionArms
        }

        pruneContextualBanditIfNeeded()
    }

    /// Returns a pacing multiplier for a given hour of day based on historical acceptance.
    /// - High friction (repeated snoozes/skips at this hour) -> stretches interval up to 1.4x.
    /// - High responsiveness -> keeps crisp 0.95x–1.0x cadence.
    public func intervalMultiplier(forHour hour: Int) -> Double {
        let clampedHour = max(0, min(23, hour))
        guard let stats = hourlyStats[clampedHour], stats.totalSamples >= 3 else {
            return 1.0
        }
        if stats.emaAcceptance < 0.45 {
            // Scale smoothly between 1.15 and 1.40
            let deficit = max(0, min(1, (0.45 - stats.emaAcceptance) / 0.45))
            return 1.15 + deficit * 0.25
        }
        if stats.emaAcceptance > 0.88 && stats.completions >= 4 {
            return 0.95
        }
        return 1.0
    }

    /// Context-aware pacing multiplier combining the Beta-Bernoulli pacing arm with hourly cadence.
    public func contextualIntervalMultiplier(
        forHour hour: Int,
        workCategory: WorkAppCategory,
        eventLoad: EventLoad
    ) -> Double {
        let hourly = intervalMultiplier(forHour: hour)
        let key = BanditContextKey(hour: hour, workCategory: workCategory, eventLoad: eventLoad).rawKey

        if let arm = contextualPacingBandit[key], arm.observations >= 3 {
            let contextMult = pacingMultiplier(from: arm, eventLoad: eventLoad)
            // Weight contextual arm more heavily once observed in this exact context
            let blended = 0.7 * contextMult + 0.3 * hourly
            return min(max(blended, 0.90), 1.45)
        }

        // Gentle courtesy stretch when user is in a high-focus calendar block without contextual data yet
        if eventLoad == .highFocus && hourly < 1.15 {
            return min(1.45, hourly + 0.08)
        }
        return hourly
    }

    /// Selects preferred body regions for the active context using either posterior mean or Thompson sampling.
    public func contextualPreferredRegions(
        forHour hour: Int,
        workCategory: WorkAppCategory,
        eventLoad: EventLoad,
        limit: Int = 3,
        useExploration: Bool = false
    ) -> [BodyRegion] {
        var rng = SystemRandomNumberGenerator()
        return contextualPreferredRegions(
            forHour: hour,
            workCategory: workCategory,
            eventLoad: eventLoad,
            limit: limit,
            useExploration: useExploration,
            using: &rng
        )
    }

    /// Deterministic testable overload taking an explicit `RandomNumberGenerator`.
    public func contextualPreferredRegions<R: RandomNumberGenerator>(
        forHour hour: Int,
        workCategory: WorkAppCategory,
        eventLoad: EventLoad,
        limit: Int = 3,
        useExploration: Bool = false,
        using rng: inout R
    ) -> [BodyRegion] {
        let key = BanditContextKey(hour: hour, workCategory: workCategory, eventLoad: eventLoad).rawKey
        let contextArms = contextualRegionBandit[key] ?? [:]

        // If we have zero contextual observations and zero global region affinity, return empty so work-mode defaults apply cleanly
        let hasContextData = contextArms.values.contains { $0.observations > 0 }
        let hasGlobalData = regionAffinity.values.contains { abs($0) > 0.2 }
        guard hasContextData || hasGlobalData else {
            return []
        }

        let workBoostSet = Set(workCategory.preferredRegions)
        let candidateRegions = BodyRegion.allCases.filter { $0 != .eyes && $0 != .cardio }

        let scored: [(region: BodyRegion, score: Double)] = candidateRegions.map { region in
            let arm = contextArms[region.rawValue] ?? ContextualBanditArm()
            let baseScore = useExploration ? arm.sampleThompson(using: &rng) : arm.mean
            let globalPrior = (regionAffinity[region.rawValue] ?? 0) * 0.05
            let workPrior = workBoostSet.contains(region) ? 0.06 : 0.0
            return (region, baseScore + globalPrior + workPrior)
        }

        return scored
            .sorted { lhs, rhs in
                if abs(lhs.score - rhs.score) > 0.0001 {
                    return lhs.score > rhs.score
                }
                return lhs.region.rawValue < rhs.region.rawValue
            }
            .prefix(limit)
            .map(\.region)
    }

    /// Human-readable summary of top learned contexts for the Settings / Learned Details panel.
    public func contextualInsights(limit: Int = 4) -> [ContextualBanditInsight] {
        let allKeys = Set(contextualPacingBandit.keys).union(contextualRegionBandit.keys)
        var entries: [ContextualBanditInsight] = []

        for rawKey in allKeys {
            guard let parsed = BanditContextKey(rawKey: rawKey) else { continue }
            let pacingArm = contextualPacingBandit[rawKey]
            let regionArms = contextualRegionBandit[rawKey] ?? [:]
            let regionObs = regionArms.values.reduce(0) { $0 + $1.observations }
            let samples = max(pacingArm?.observations ?? 0, regionObs)
            guard samples > 0 else { continue }

            let acceptance = pacingArm?.mean ?? 0.8
            let mult = pacingArm.map { pacingMultiplier(from: $0, eventLoad: parsed.eventLoad) } ?? 1.0
            let topRegions = regionArms
                .filter { $0.value.observations > 0 && $0.value.mean >= 0.55 }
                .sorted { lhs, rhs in
                    if abs(lhs.value.mean - rhs.value.mean) > 0.001 {
                        return lhs.value.mean > rhs.value.mean
                    }
                    return lhs.value.observations > rhs.value.observations
                }
                .compactMap { BodyRegion(rawValue: $0.key) }
                .prefix(2)

            entries.append(
                ContextualBanditInsight(
                    contextKey: rawKey,
                    contextLabel: parsed.displayLabel,
                    acceptanceRate: acceptance,
                    pacingMultiplier: mult,
                    samples: samples,
                    topRegions: Array(topRegions)
                )
            )
        }

        return entries
            .sorted { lhs, rhs in
                if lhs.samples != rhs.samples { return lhs.samples > rhs.samples }
                return lhs.contextLabel < rhs.contextLabel
            }
            .prefix(limit)
            .map { $0 }
    }

    public func dominantWorkCategoryToday() -> WorkAppCategory? {
        guard let (raw, seconds) = appCategorySecondsToday.max(by: { $0.value < $1.value }),
              seconds >= 120,
              let category = WorkAppCategory(rawValue: raw) else {
            return nil
        }
        return category
    }

    public func workBreakdownToday() -> [(category: WorkAppCategory, seconds: TimeInterval)] {
        appCategorySecondsToday.compactMap { key, seconds -> (WorkAppCategory, TimeInterval)? in
            guard seconds >= 10, let category = WorkAppCategory(rawValue: key) else { return nil }
            return (category, seconds)
        }
        .sorted { $0.1 > $1.1 }
    }

    public func topPreferredRegions(limit: Int = 3) -> [BodyRegion] {
        let sorted = regionAffinity
            .filter { $0.value > 0.2 }
            .sorted { $0.value > $1.value }
            .compactMap { BodyRegion(rawValue: $0.key) }
        return Array(sorted.prefix(limit))
    }

    public func avoidedExerciseIDs() -> Set<String> {
        Set(exerciseAffinity.filter { $0.value <= -1.0 }.map(\.key))
    }

    public func favoredExerciseNames(limit: Int = 3) -> [String] {
        let sorted = exerciseAffinity
            .filter { $0.value > 0.3 }
            .sorted { $0.value > $1.value }
            .compactMap { ExerciseLibrary.exercise(withID: $0.key)?.name }
        return Array(sorted.prefix(limit))
    }

    public func avoidedExerciseNames() -> [String] {
        avoidedExerciseIDs()
            .sorted()
            .compactMap { ExerciseLibrary.exercise(withID: $0)?.name }
    }

    public func hourlyPacingAdjustments() -> [HourlyPacingEntry] {
        hourlyStats.keys.sorted().compactMap { hour in
            guard let stats = hourlyStats[hour], stats.totalSamples > 0 else { return nil }
            return HourlyPacingEntry(
                hour: hour,
                multiplier: intervalMultiplier(forHour: hour),
                acceptance: stats.emaAcceptance,
                samples: stats.totalSamples
            )
        }
    }

    public func adaptedHoursDescription() -> [String] {
        hourlyStats.keys.sorted().compactMap { hour in
            guard let stats = hourlyStats[hour], stats.totalSamples >= 3, stats.emaAcceptance < 0.45 else {
                return nil
            }
            return String(format: "%02d:00", hour)
        }
    }

    public func insightSummary() -> String? {
        var parts: [String] = []
        let extendedHours = adaptedHoursDescription()
        if !extendedHours.isEmpty {
            let preview = extendedHours.prefix(3).joined(separator: ", ")
            parts.append("longer focus pacing around \(preview)")
        } else if let strongContext = contextualInsights(limit: 1).first, strongContext.samples >= 3 {
            if strongContext.pacingMultiplier > 1.05 {
                parts.append("calmer pacing during \(strongContext.contextLabel)")
            } else if !strongContext.topRegions.isEmpty {
                let regionText = strongContext.topRegions.map(\.displayName).joined(separator: " & ")
                parts.append("\(strongContext.contextLabel): favors \(regionText)")
            }
        }
        let favored = topPreferredRegions(limit: 2).map(\.displayName)
        if !favored.isEmpty && parts.isEmpty {
            parts.append("favors \(favored.joined(separator: " & "))")
        }
        if let dominant = dominantWorkCategoryToday(), dominant != .other {
            parts.append("mode: \(dominant.displayName)")
        }
        guard !parts.isEmpty else { return nil }
        return "Adapted: " + parts.joined(separator: " · ")
    }

    private func pacingMultiplier(from arm: ContextualBanditArm, eventLoad: EventLoad) -> Double {
        guard arm.observations >= 3 else { return 1.0 }
        let acceptance = arm.mean
        if acceptance < 0.50 {
            let deficit = max(0, min(1, (0.50 - acceptance) / 0.50))
            let loadBonus = eventLoad == .highFocus ? 0.05 : 0.0
            return min(1.45, 1.12 + deficit * 0.28 + loadBonus)
        }
        if acceptance > 0.85 && arm.observations >= 4 {
            return 0.95
        }
        return 1.0
    }

    private mutating func pruneContextualBanditIfNeeded() {
        let maxContexts = 64
        if contextualPacingBandit.count > maxContexts {
            let keep = Set(
                contextualPacingBandit
                    .sorted { $0.value.observations > $1.value.observations }
                    .prefix(maxContexts)
                    .map(\.key)
            )
            contextualPacingBandit = contextualPacingBandit.filter { keep.contains($0.key) }
        }
        if contextualRegionBandit.count > maxContexts {
            let keep = Set(
                contextualRegionBandit
                    .sorted { lhs, rhs in
                        lhs.value.values.reduce(0) { $0 + $1.observations }
                            > rhs.value.values.reduce(0) { $0 + $1.observations }
                    }
                    .prefix(maxContexts)
                    .map(\.key)
            )
            contextualRegionBandit = contextualRegionBandit.filter { keep.contains($0.key) }
        }
    }

    private mutating func decayAllExerciseAffinities() {
        for key in exerciseAffinity.keys {
            exerciseAffinity[key]? *= 0.96
        }
    }
}
