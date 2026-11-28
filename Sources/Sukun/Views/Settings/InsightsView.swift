import SukunCore
import SwiftUI

/// Anti-guilt 7-day / 30-day wellness & private prayer rhythm dashboard.
/// Focuses on sitting-bout health (<30m / 30–60m / 60m+), body region balance,
/// rolling consistency without toxic streak resets, and private non-gamified prayer rhythm.
struct InsightsView: View {
    @Bindable var coordinator: AppCoordinator

    @State private var windowDays: Int = 7
    @State private var coachInput: String = ""
    @State private var isRefreshingReflection: Bool = false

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
                return lhs.region.displayName < rhs.region.displayName
            }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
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
                Text("Calm Insights")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                Text("Local-only patterns — steady rhythm over perfection.")
                    .font(.system(size: 11.5, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("Window", selection: $windowDays) {
                Text("7 Days").tag(7)
                Text("30 Days").tag(30)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 150)
        }
    }

    // MARK: - Anti-Guilt Rolling Consistency

    private var consistencyOverviewCard: some View {
        let totalStretches = records.reduce(0) { $0 + $1.stats.stretchesCompleted }
        let totalAway = records.reduce(0) { $0 + $1.stats.naturalBreaksCredited }
        let totalEyes = records.reduce(0) { $0 + $1.stats.eyeResetsCompleted }

        return GroupBox("Rolling Rhythm (\(windowDays) Days)") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Movement on \(activeDays) of the last \(windowDays) days")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                    Spacer()
                    Text("No streaks · Rest days count")
                        .font(.system(size: 10.5, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                // Gentle presence bars for each day in window (last 7 or 14 visual pills)
                let visualRecords = Array(records.suffix(min(windowDays, 14)))
                HStack(spacing: 4) {
                    ForEach(visualRecords) { record in
                        let breaks = record.stats.totalCompletedBreaks
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(breaks > 0 ? Color.orange.opacity(min(1.0, 0.35 + Double(breaks) * 0.14)) : Color.secondary.opacity(0.14))
                                .frame(height: 18)
                                .help("\(record.dateKey): \(breaks) breaks")
                            if windowDays <= 7 {
                                Text(shortDayLabel(record.dateKey))
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }

                HStack(spacing: 10) {
                    StatBadge(title: "Stretches", value: "\(totalStretches)", icon: "figure.cooldown")
                    StatBadge(title: "Natural Away", value: "\(totalAway)", icon: "cup.and.saucer.fill")
                    StatBadge(title: "Eye Resets", value: "\(totalEyes)", icon: "eye.fill")
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Sitting Bout Distribution

    private var sittingBoutsCard: some View {
        let under30 = boutTotals[.under30m] ?? 0
        let mid = boutTotals[.between30And60m] ?? 0
        let over60 = boutTotals[.over60m] ?? 0
        let total = max(1, under30 + mid + over60)
        let hasData = (under30 + mid + over60) > 0

        return GroupBox("Sitting Bout Health") {
            VStack(alignment: .leading, spacing: 10) {
                if hasData {
                    GeometryReader { geo in
                        HStack(spacing: 3) {
                            if under30 > 0 {
                                Capsule()
                                    .fill(Color.green.opacity(0.82))
                                    .frame(width: max(8, geo.size.width * CGFloat(under30) / CGFloat(total)))
                            }
                            if mid > 0 {
                                Capsule()
                                    .fill(Color.orange.opacity(0.82))
                                    .frame(width: max(8, geo.size.width * CGFloat(mid) / CGFloat(total)))
                            }
                            if over60 > 0 {
                                Capsule()
                                    .fill(Color.red.opacity(0.75))
                                    .frame(width: max(8, geo.size.width * CGFloat(over60) / CGFloat(total)))
                            }
                        }
                    }
                    .frame(height: 10)

                    HStack(spacing: 14) {
                        boutLegend(color: .green, label: "< 30m", count: under30)
                        boutLegend(color: .orange, label: "30–60m", count: mid)
                        boutLegend(color: .red.opacity(0.8), label: "60m+", count: over60)
                    }
                } else {
                    Text("Sitting bouts appear here as you finish breaks or step away during work.")
                        .font(.system(size: 11.5, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                Text("Breaking sitting bouts under 30–60 minutes keeps circulation and focus steady without requiring long breaks.")
                    .font(.system(size: 10.5, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
        }
    }

    private func boutLegend(color: Color, label: String, count: Int) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(.secondary)
            Text("\(count)")
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
        }
    }

    // MARK: - Body Region Balance

    private var bodyRegionBalanceCard: some View {
        let maxCount = max(1, regionTotals.map(\.count).max() ?? 1)
        let leastStretched = regionTotals.last?.region

        return GroupBox("Body Region Balance") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(regionTotals.prefix(6), id: \.region) { item in
                    HStack(spacing: 8) {
                        Image(systemName: item.region.sfSymbol)
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                            .frame(width: 16)

                        Text(item.region.displayName)
                            .font(.system(size: 11.5, design: .rounded))
                            .frame(width: 112, alignment: .leading)

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.quaternary.opacity(0.5))
                                if item.count > 0 {
                                    Capsule()
                                        .fill(Color.orange.opacity(0.78))
                                        .frame(width: max(6, geo.size.width * CGFloat(item.count) / CGFloat(maxCount)))
                                }
                            }
                        }
                        .frame(height: 7)

                        Text("\(item.count)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, alignment: .trailing)
                    }
                }

                if let region = leastStretched {
                    HStack {
                        Text("Could use gentle care: \(region.displayName)")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Stretch \(region.displayName)") {
                            coordinator.triggerStretch(for: region)
                        }
                        .font(.system(size: 11))
                        .buttonStyle(.bordered)
                    }
                    .padding(.top, 4)
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Private Non-Gamified Prayer Rhythm

    private var privatePrayerRhythmCard: some View {
        let sevenDayRecords = coordinator.history.recentRecords(days: 7)

        return GroupBox("Private Prayer Rhythm (Last 7 Days)") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 0) {
                    Text("Day")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .frame(width: 52, alignment: .leading)

                    ForEach(PrayerName.obligatoryPrayers) { prayer in
                        Text(prayer.displayName)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }

                ForEach(sevenDayRecords) { record in
                    let doneSet = record.completedPrayerSet
                    HStack(spacing: 0) {
                        Text(shortDayLabel(record.dateKey))
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(width: 52, alignment: .leading)

                        ForEach(PrayerName.obligatoryPrayers) { prayer in
                            let done = doneSet.contains(prayer)
                            Circle()
                                .fill(done ? Color.teal.opacity(0.85) : Color.secondary.opacity(0.18))
                                .frame(width: 9, height: 9)
                                .frame(maxWidth: .infinity)
                                .help("\(record.dateKey) · \(prayer.displayName)")
                        }
                    }
                }

                Text("Stored privately on this Mac only — quiet personal reflection, never scored.")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .padding(.top, 2)
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - AI Reflection & Interactive Multi-Turn Streaming Coach

    private var reflectionAndCoachCard: some View {
        GroupBox("On-Device Break Coach") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(coordinator.coachAvailability.label, systemImage: "sparkles")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                    Spacer()

                    if !coordinator.coachMessages.isEmpty {
                        Button("New Chat") {
                            coordinator.resetCoachChat()
                        }
                        .font(.system(size: 11))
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
                            Label("Refresh Reflection", systemImage: "arrow.clockwise")
                                .font(.system(size: 11))
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(isRefreshingReflection)
                }

                if let summary = coordinator.dailySummary, !summary.isEmpty {
                    Text(summary)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10).fill(.orange.opacity(0.08)))
                }

                // Quick one-tap coaching chips
                HStack(spacing: 6) {
                    quickChip("Stretch my neck")
                    quickChip("Eye relief")
                    quickChip("Busy 45m")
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
                                withAnimation(.easeOut(duration: 0.2)) {
                                    proxy.scrollTo(lastID, anchor: .bottom)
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
                    TextField("Ask coach (e.g. 'stretch my neck', 'next prayer?', 'busy 30m')", text: $coachInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))
                        .onSubmit { submitCoach() }

                    Button {
                        submitCoach()
                    } label: {
                        if coordinator.isAskingCoach {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 11.5))
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .disabled(coachInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || coordinator.isAskingCoach)
                }
            }
            .padding(.vertical, 4)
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
                            .font(.system(size: 11.5, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text(message.text)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isUser ? Color.orange.opacity(0.16) : Color.secondary.opacity(0.12))
            )

            if !isUser { Spacer(minLength: 24) }
        }
    }

    private func quickChip(_ text: String) -> some View {
        Button(text) {
            Task { await coordinator.askCoach(text) }
        }
        .font(.system(size: 11, design: .rounded))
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
