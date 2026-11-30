import SukunCore
import SwiftUI

/// Anti-guilt 7-day / 30-day wellness & private prayer rhythm dashboard.
/// Focuses on sitting-bout health (<30m / 30–60m / 60m+), body region balance,
/// rolling consistency without toxic streak resets, private non-gamified prayer rhythm,
/// and the native Apple `FoundationModels` on-device Break Coach.
struct InsightsView: View {
    @Bindable var coordinator: AppCoordinator

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var windowDays: Int = 7
    @State private var coachInput: String = ""
    @State private var isRefreshingReflection: Bool = false

    private var loc: LocalizationController { coordinator.localization }

    private var records: [DailyHistoryRecord] {
        coordinator.history.recentRecords(days: windowDays)
    }

    private var activeDays: Int {
        coordinator.history.activeMovementDays(inLast: windowDays)
    }

    private var boutTotals: [SittingBoutBucket: Int] {
        coordinator.history.sittingBoutTotals(inLast: windowDays)
    }

    private var regionTotals: [(region: BodyRegion, count: Int)] {
        var counts: [BodyRegion: Int] = [:]
        for record in records {
            for (raw, count) in record.stats.regionCounts {
                if let region = BodyRegion(rawValue: raw) {
                    counts[region, default: 0] += count
                }
            }
        }
        return BodyRegion.allCases
            .filter { $0 != .eyes }
            .map { (region: $0, count: counts[$0] ?? 0) }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return ContentText.bodyRegion(lhs.region) < ContentText.bodyRegion(rhs.region)
            }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SukunSpace.lg) {
            headerBar
            consistencyOverviewCard
            sittingBoutsCard
            bodyRegionBalanceCard

            if coordinator.preferences.prayer.isEnabled {
                privatePrayerRhythmCard
            }

            reflectionAndCoachCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(loc.t("nav.insights", fallback: "Calm Insights"))
                    .font(SukunType.pageTitle)
                Text(loc.t("insights.heading", fallback: "Small movement beats perfect days."))
                    .font(SukunType.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("Window", selection: $windowDays) {
                Text("7d").tag(7)
                Text("30d").tag(30)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 120)
        }
    }

    // MARK: - Anti-Guilt Rolling Consistency

    private var consistencyOverviewCard: some View {
        let totalStretches = records.reduce(0) { $0 + $1.stats.stretchesCompleted }
        let totalAway = records.reduce(0) { $0 + $1.stats.naturalBreaksCredited }
        let totalEyes = records.reduce(0) { $0 + $1.stats.eyeResetsCompleted }

        return SukunCard {
            SukunEyebrow(text: loc.t("insights.eyebrow", fallback: "CONSISTENCY, NOT STREAKS"))

            HStack(alignment: .firstTextBaseline) {
                Text(loc.f("overview.daysOfWindow", activeDays, windowDays, fallback: "\(activeDays) of \(windowDays) days"))
                    .font(SukunType.sectionTitle)
                Spacer()
                Text(loc.t("insights.body", fallback: "Rest days count"))
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            let visualRecords = Array(records.suffix(min(windowDays, 14)))
            HStack(spacing: 4) {
                ForEach(visualRecords) { record in
                    let breaks = record.stats.totalCompletedBreaks
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(breaks > 0 ? Color.orange.opacity(min(1.0, 0.35 + Double(breaks) * 0.14)) : Color.secondary.opacity(0.16))
                            .frame(height: 18)
                            .help("\(record.dateKey): \(breaks)")
                        if windowDays <= 7 {
                            Text(shortDayLabel(record.dateKey))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            HStack(spacing: 10) {
                StatBadge(title: loc.t("overview.breaks", fallback: "Breaks"), value: "\(totalStretches)", icon: "figure.cooldown")
                StatBadge(title: loc.t("overview.natural", fallback: "Natural"), value: "\(totalAway)", icon: "cup.and.saucer.fill")
                StatBadge(title: loc.t("overview.eyeReset", fallback: "Eye Resets"), value: "\(totalEyes)", icon: "eye.fill")
            }
        }
    }

    // MARK: - Sitting Bout Distribution

    private var sittingBoutsCard: some View {
        let under30 = boutTotals[.under30m] ?? 0
        let mid = boutTotals[.between30And60m] ?? 0
        let over60 = boutTotals[.over60m] ?? 0
        let total = max(1, under30 + mid + over60)
        let hasData = (under30 + mid + over60) > 0

        return SukunCard {
            SukunEyebrow(text: loc.t("insights.sittingEyebrow", fallback: "SITTING BOUTS"))

            if hasData {
                GeometryReader { geo in
                    HStack(spacing: 3) {
                        if under30 > 0 {
                            Capsule()
                                .fill(Color.green.opacity(0.84))
                                .frame(width: max(8, geo.size.width * CGFloat(under30) / CGFloat(total)))
                        }
                        if mid > 0 {
                            Capsule()
                                .fill(Color.orange.opacity(0.84))
                                .frame(width: max(8, geo.size.width * CGFloat(mid) / CGFloat(total)))
                        }
                        if over60 > 0 {
                            Capsule()
                                .fill(Color.red.opacity(0.78))
                                .frame(width: max(8, geo.size.width * CGFloat(over60) / CGFloat(total)))
                        }
                    }
                }
                .frame(height: 10)

                HStack(spacing: 16) {
                    boutLegend(color: .green, label: loc.t("insights.under30", fallback: "Under 30m"), count: under30)
                    boutLegend(color: .orange, label: loc.t("insights.between30And60", fallback: "30–60m"), count: mid)
                    boutLegend(color: .red.opacity(0.85), label: loc.t("insights.over60", fallback: "60m+"), count: over60)
                }
            } else {
                Text(loc.t("common.notEnoughData", fallback: "Sitting bouts appear here as you finish breaks or step away during work."))
                    .font(SukunType.callout)
                    .foregroundStyle(.secondary)
            }

            Text(loc.t("insights.sittingBody", fallback: "Bouts under 30 minutes carry meaningfully lower cardiometabolic risk than unbroken 60-minute blocks."))
                .font(SukunType.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func boutLegend(color: Color, label: String, count: Int) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
                .font(SukunType.caption)
                .foregroundStyle(.secondary)
            Text("\(count)")
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
        }
    }

    // MARK: - Body Region Balance

    private var bodyRegionBalanceCard: some View {
        let maxCount = max(1, regionTotals.map(\.count).max() ?? 1)
        let leastStretched = regionTotals.last?.region

        return SukunCard {
            SukunEyebrow(text: loc.t("insights.regionsEyebrow", fallback: "BODY REGION BALANCE"))

            ForEach(regionTotals.prefix(6), id: \.region) { item in
                HStack(spacing: 8) {
                    Image(systemName: item.region.sfSymbol)
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                        .frame(width: 18)

                    Text(ContentText.bodyRegion(item.region))
                        .font(SukunType.captionMedium)
                        .frame(width: 132, alignment: .leading)
                        .lineLimit(1)

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.quaternary.opacity(0.5))
                            if item.count > 0 {
                                Capsule()
                                    .fill(Color.orange.opacity(0.80))
                                    .frame(width: max(6, geo.size.width * CGFloat(item.count) / CGFloat(maxCount)))
                            }
                        }
                    }
                    .frame(height: 7)

                    Text("\(item.count)")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, alignment: .trailing)
                }
            }

            if let region = leastStretched {
                HStack {
                    Text(ContentText.bodyRegion(region))
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("\(loc.t("common.startNow", fallback: "Start")) · \(ContentText.bodyRegion(region))") {
                        coordinator.triggerStretch(for: region)
                    }
                    .font(SukunType.captionMedium)
                    .buttonStyle(.bordered)
                }
                .padding(.top, 4)
            }
        }
    }

    // MARK: - Private Non-Gamified Prayer Rhythm

    private var privatePrayerRhythmCard: some View {
        let sevenDayRecords = coordinator.history.recentRecords(days: 7)

        return SukunCard(accentColor: .teal) {
            SukunEyebrow(text: loc.t("insights.prayerEyebrow", fallback: "PRIVATE PRAYER RHYTHM"), color: .teal)

            HStack(spacing: 0) {
                Text("Day")
                    .font(SukunType.captionMedium)
                    .foregroundStyle(.secondary)
                    .frame(width: 56, alignment: .leading)

                ForEach(PrayerName.obligatoryPrayers) { prayer in
                    Text(ContentText.prayerName(prayer))
                        .font(SukunType.captionMedium)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .lineLimit(1)
                }
            }

            ForEach(sevenDayRecords) { record in
                let doneSet = record.completedPrayerSet
                HStack(spacing: 0) {
                    Text(shortDayLabel(record.dateKey))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .leading)

                    ForEach(PrayerName.obligatoryPrayers) { prayer in
                        let done = doneSet.contains(prayer)
                        Circle()
                            .fill(done ? Color.teal.opacity(0.88) : Color.secondary.opacity(0.20))
                            .frame(width: 10, height: 10)
                            .frame(maxWidth: .infinity)
                            .help("\(record.dateKey) · \(ContentText.prayerName(prayer))")
                    }
                }
            }

            Text("Stored privately on this Mac only — quiet personal reflection, never scored.")
                .font(SukunType.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 2)
        }
    }

    // MARK: - Apple FoundationModels On-Device Reflection & Coach

    private var reflectionAndCoachCard: some View {
        SukunCard {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    SukunEyebrow(text: loc.t("insights.coachEyebrow", fallback: "SUKUN COACH"))
                    Label(coordinator.coachAvailability.label, systemImage: "sparkles")
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if !coordinator.coachMessages.isEmpty {
                    Button("New Chat") {
                        coordinator.resetCoachChat()
                    }
                    .font(SukunType.captionMedium)
                    .buttonStyle(.bordered)
                    .disabled(coordinator.isAskingCoach)
                }

                Button {
                    isRefreshingReflection = true
                    Task {
                        await coordinator.refreshDailyReflection()
                        isRefreshingReflection = false
                    }
                } label: {
                    if isRefreshingReflection {
                        ProgressView().controlSize(.small)
                    } else {
                        Label(loc.t("common.refresh", fallback: "Refresh"), systemImage: "arrow.clockwise")
                            .font(SukunType.captionMedium)
                    }
                }
                .buttonStyle(.bordered)
                .disabled(isRefreshingReflection)
            }

            if let summary = coordinator.dailySummary, !summary.isEmpty {
                Text(summary)
                    .font(SukunType.callout)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: SukunRadius.control).fill(.orange.opacity(0.08)))
            }

            HStack(spacing: 6) {
                quickChip(loc.t("insights.coachChipStretch", fallback: "What should I stretch?"))
                quickChip(loc.t("insights.coachChipPlan", fallback: "Plan my afternoon"))
                quickChip(loc.t("insights.coachChipNeck", fallback: "Why does my neck ache?"))
                if coordinator.preferences.prayer.isEnabled {
                    quickChip("Next prayer?")
                }
            }

            if !coordinator.coachMessages.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(coordinator.coachMessages) { message in
                                coachMessageBubble(message)
                                    .id(message.id)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 2)
                    }
                    .frame(maxHeight: 190)
                    .onChange(of: coordinator.coachMessages.count) { _, _ in
                        if let lastID = coordinator.coachMessages.last?.id {
                            if reduceMotion {
                                proxy.scrollTo(lastID, anchor: .bottom)
                            } else {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    proxy.scrollTo(lastID, anchor: .bottom)
                                }
                            }
                        }
                    }
                    .onChange(of: coordinator.coachChatReply) { _, _ in
                        if let lastID = coordinator.coachMessages.last?.id {
                            proxy.scrollTo(lastID, anchor: .bottom)
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                TextField(loc.t("insights.coachAsk", fallback: "Ask on-device coach…"), text: $coachInput)
                    .textFieldStyle(.roundedBorder)
                    .font(SukunType.callout)
                    .onSubmit { submitCoach() }

                Button {
                    submitCoach()
                } label: {
                    if coordinator.isAskingCoach {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 12))
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .disabled(coachInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || coordinator.isAskingCoach)
            }
        }
    }

    @ViewBuilder
    private func coachMessageBubble(_ message: CoachChatMessage) -> some View {
        let isUser = message.role == .user
        HStack {
            if isUser { Spacer(minLength: 36) }

            Group {
                if message.text.isEmpty && !isUser {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text("Thinking…")
                            .font(SukunType.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text(message.text)
                        .font(SukunType.callout)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: SukunRadius.control, style: .continuous)
                    .fill(isUser ? Color.orange.opacity(0.16) : Color.secondary.opacity(0.12))
            )

            if !isUser { Spacer(minLength: 24) }
        }
    }

    private func quickChip(_ text: String) -> some View {
        Button(text) {
            Task { await coordinator.askCoach(text) }
        }
        .font(SukunType.caption)
        .buttonStyle(.bordered)
        .disabled(coordinator.isAskingCoach)
    }

    private func submitCoach() {
        let prompt = coachInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        coachInput = ""
        Task { await coordinator.askCoach(prompt) }
    }

    private func shortDayLabel(_ dateKey: String) -> String {
        let parts = dateKey.split(separator: "-")
        guard parts.count == 3 else { return dateKey }
        return "\(parts[1])/\(parts[2])"
    }
}
