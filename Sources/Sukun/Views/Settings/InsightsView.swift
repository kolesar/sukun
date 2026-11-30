import SukunCore
import SwiftUI

private enum InsightsWindowOption: Int, CaseIterable, Identifiable {
    case sevenDays = 7
    case thirtyDays = 30

    var id: Int { rawValue }
    var label: String { "\(rawValue)d" }
}

/// Anti-guilt 7-day / 30-day wellness & private prayer rhythm dashboard.
/// Focuses on sitting-bout health (<30m / 30–60m / 60m+), body region balance,
/// rolling consistency without toxic streak resets, private non-gamified prayer rhythm,
/// and the native Apple `FoundationModels` on-device Break Coach.
struct InsightsView: View {
    @Bindable var coordinator: AppCoordinator

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var windowOption: InsightsWindowOption = .sevenDays
    @State private var coachInput: String = ""
    @State private var isRefreshingReflection: Bool = false
    @State private var isRequestingCalendar: Bool = false

    private var loc: LocalizationController { coordinator.localization }
    private var windowDays: Int { windowOption.rawValue }

    private var records: [DailyHistoryRecord] {
        coordinator.history.recentRecords(days: windowDays)
    }

    private var rhythm: WorkRhythmSummary {
        coordinator.workRhythm(days: windowDays)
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
            meetingsRhythmCard
            activityAndFocusRhythmCard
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
        HStack(alignment: .center, spacing: SukunSpace.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(loc.t("nav.insights", fallback: "Calm Insights"))
                    .font(SukunType.pageTitle)
                Text(loc.t("insights.heading", fallback: "Small movement beats perfect days."))
                    .font(SukunType.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: SukunSpace.sm)

            SukunSegmentedControl(
                options: Array(InsightsWindowOption.allCases),
                selection: $windowOption,
                accessibilityLabel: loc.t("nav.insights", fallback: "Window")
            ) { option in
                option.label
            }
        }
    }

    // MARK: - Anti-Guilt Rolling Consistency

    private var consistencyOverviewCard: some View {
        let totalStretches = records.reduce(0) { $0 + $1.stats.stretchesCompleted }
        let totalAway = records.reduce(0) { $0 + $1.stats.naturalBreaksCredited }
        let totalEyes = records.reduce(0) { $0 + $1.stats.eyeResetsCompleted }

        return SukunCard {
            SukunEyebrow(text: loc.t("insights.eyebrow", fallback: "CONSISTENCY, NOT STREAKS"))

            Text(loc.f("overview.daysOfWindow", activeDays, windowDays, fallback: "\(activeDays) of \(windowDays) days"))
                .font(SukunType.sectionTitle)

            Text(loc.t("insights.body", fallback: "Sukun never scolds a missed day. Every completed break and natural pause counts."))
                .font(SukunType.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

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

                SukunFlowLayout(spacing: 16, lineSpacing: 6) {
                    boutLegend(color: .green, label: loc.t("insights.under30", fallback: "Under 30m"), count: under30)
                    boutLegend(color: .orange, label: loc.t("insights.between30And60", fallback: "30–60m"), count: mid)
                    boutLegend(color: .red.opacity(0.85), label: loc.t("insights.over60", fallback: "60m+"), count: over60)
                }
            } else {
                Text(loc.t("common.notEnoughData", fallback: "Sitting bouts appear here as you finish breaks or step away during work."))
                    .font(SukunType.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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

    // MARK: - Meetings & Day Shape

    private var meetingsRhythmCard: some View {
        let summary = rhythm
        let avgMeetingsText = summary.hasMeetingData
            ? String(format: "%.1f", summary.averageMeetingsPerWorkDay)
            : "0"
        let avgDurationText = formatCompactDuration(minutes: summary.averageMeetingMinutesPerWorkDay)
        let maxPeriodCount = max(1, summary.meetingsByPeriod.values.max() ?? 1)

        return SukunCard {
            HStack(alignment: .center, spacing: SukunSpace.sm) {
                SukunEyebrow(text: loc.t("insights.meetingsEyebrow", fallback: "MEETINGS & DAY SHAPE"), color: .blue)
                Spacer(minLength: SukunSpace.xs)
                if let heaviest = summary.heaviestMeetingPeriod {
                    SukunBadge(
                        text: loc.f("insights.heaviestPrefix", localizedTimeBucket(heaviest), fallback: "Heaviest: \(heaviest.displayName)"),
                        symbol: "calendar.badge.clock",
                        tint: .blue
                    )
                }
            }

            if summary.hasMeetingData {
                HStack(spacing: SukunSpace.sm) {
                    SukunStatTile(
                        label: loc.t("insights.avgPerWorkday", fallback: "Avg / workday"),
                        value: avgMeetingsText,
                        detail: "\(summary.totalMeetings) (\(windowDays)d)",
                        tint: .blue
                    )
                    SukunStatTile(
                        label: loc.t("insights.inMeetings", fallback: "In meetings"),
                        value: avgDurationText,
                        detail: loc.t("overview.dailyAverage", fallback: "Daily average"),
                        tint: .primary
                    )
                    SukunStatTile(
                        label: loc.t("insights.backToBack", fallback: "Back-to-back"),
                        value: "\(summary.totalBackToBackChains)",
                        detail: loc.t("insights.tightTransitions", fallback: "tight transitions"),
                        tint: summary.totalBackToBackChains > 0 ? .orange : .green
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(loc.t("insights.meetingDistribution", fallback: "MEETING DISTRIBUTION BY TIME OF DAY"))
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)

                    ForEach(TimeOfDayBucket.allCases, id: \.self) { bucket in
                        let count = summary.meetingsByPeriod[bucket] ?? 0
                        let isHeaviest = summary.heaviestMeetingPeriod == bucket && count > 0
                        let bucketLabel = localizedTimeBucket(bucket)
                        HStack(spacing: 8) {
                            Text(bucketLabel)
                                .font(SukunType.captionMedium)
                                .foregroundStyle(isHeaviest ? .primary : .secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.82)
                                .frame(width: 110, alignment: .leading)

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color.primary.opacity(contrast == .increased ? 0.14 : 0.08))
                                    if count > 0 {
                                        Capsule()
                                            .fill(isHeaviest ? Color.blue.opacity(0.88) : Color.blue.opacity(0.45))
                                            .frame(width: max(8, geo.size.width * CGFloat(count) / CGFloat(maxPeriodCount)))
                                    }
                                }
                            }
                            .frame(height: 8)

                            Text("\(count)")
                                .font(.system(size: 12, weight: isHeaviest ? .semibold : .regular, design: .monospaced))
                                .foregroundStyle(isHeaviest ? .primary : .secondary)
                                .frame(width: 28, alignment: .trailing)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(bucketLabel): \(count)")
                    }
                }
                .padding(.top, 2)

                Text(loc.t("insights.meetingsNote", fallback: "Sukun automatically yields during calls and queues gentle upper-body decompression after 20+ minute meetings."))
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let prompt = coordinator.integrations.appleCalendarPermissionPrompt(preferences: coordinator.preferences) {
                SukunInlineBanner(
                    symbol: prompt == .requestAccess ? "calendar.badge.clock" : "calendar.badge.exclamationmark",
                    title: prompt == .requestAccess
                        ? loc.t("calendarBanner.requestTitle", fallback: "Connect Apple Calendar to protect your meetings")
                        : loc.t("calendarBanner.disabledTitle", fallback: "Apple Calendar access is turned off in macOS"),
                    subtitle: prompt == .requestAccess
                        ? loc.t("calendarBanner.requestSub", fallback: "Grant local read-only access so Sukun automatically yields to calls and schedules breaks around meeting blocks.")
                        : loc.t("calendarBanner.disabledSub", fallback: "Enable Sukun under System Settings → Privacy & Security → Calendars."),
                    tint: prompt == .requestAccess ? .blue : .orange,
                    actionLabel: prompt == .requestAccess
                        ? loc.t("calendarBanner.allowAction", fallback: "Allow Access")
                        : loc.t("calendarBanner.settingsAction", fallback: "Open Settings"),
                    isBusy: isRequestingCalendar,
                    compact: true,
                    onAction: {
                        if prompt == .requestAccess {
                            isRequestingCalendar = true
                            Task {
                                await coordinator.requestCalendarAccessAndRefresh()
                                isRequestingCalendar = false
                            }
                        } else {
                            coordinator.integrations.openCalendarPrivacySettings()
                        }
                    }
                )
            } else {
                SukunEmptyState(
                    symbol: "calendar.badge.clock",
                    title: loc.t("insights.noMeetingsTitle", fallback: "No meetings recorded in this window"),
                    message: loc.t("insights.noMeetingsBody", fallback: "Busy calendar events and live microphone/camera calls will appear here automatically as you work.")
                )
            }
        }
    }

    // MARK: - Daily Activity, Peak Focus & Adaptive Plan

    private var activityAndFocusRhythmCard: some View {
        let summary = rhythm
        let range = summary.activeWorkHoursRange
        let visiblePoints = summary.hourlyPoints.filter { range.contains($0.hour) }
        let maxTotal = max(15.0, visiblePoints.map(\.totalAvgMinutes).max() ?? 60.0)
        let guidance = coordinator.currentAdaptiveGuidance

        return SukunCard {
            HStack(alignment: .center, spacing: SukunSpace.sm) {
                SukunEyebrow(text: loc.t("insights.rhythmEyebrow", fallback: "DAILY RHYTHM & PEAK FOCUS"), color: .indigo)
                Spacer(minLength: SukunSpace.xs)
                if summary.focusSharePercent > 0 {
                    SukunBadge(
                        text: loc.f("insights.deepFocusShare", summary.focusSharePercent, fallback: "\(summary.focusSharePercent)% deep focus"),
                        symbol: "sparkles",
                        tint: .indigo
                    )
                }
            }

            // Key learned rhythm pills
            HStack(spacing: SukunSpace.sm) {
                SukunStatTile(
                    label: loc.t("insights.peakFocus", fallback: "Peak focus"),
                    value: summary.peakFocusWindow?.formattedRange ?? loc.t("insights.learning", fallback: "Learning…"),
                    detail: summary.peakFocusWindow != nil
                        ? loc.t("insights.protectedFlow", fallback: "protected flow window")
                        : loc.t("common.collecting", fallback: "Collecting rhythm…"),
                    tint: .indigo
                )
                SukunStatTile(
                    label: loc.t("insights.bestBreakHours", fallback: "Best break hours"),
                    value: summary.mostReceptiveBreakWindow?.formattedRange ?? loc.t("insights.learning", fallback: "Learning…"),
                    detail: summary.mostReceptiveBreakWindow != nil
                        ? loc.t("insights.highestCompletion", fallback: "highest completion")
                        : loc.t("common.collecting", fallback: "Collecting rhythm…"),
                    tint: .green
                )
            }

            if summary.hasHourlyActivityData {
                VStack(alignment: .leading, spacing: 8) {
                    // Stacked vertical hourly bars
                    HStack(alignment: .bottom, spacing: 5) {
                        ForEach(visiblePoints) { point in
                            let isPeak = summary.peakFocusWindow?.contains(hour: point.hour) ?? false
                            let chartHeight: CGFloat = 78
                            let deepH = chartHeight * CGFloat(point.avgDeepFocusMinutes / maxTotal)
                            let generalH = chartHeight * CGFloat(point.avgGeneralDeskMinutes / maxTotal)
                            let meetingH = chartHeight * CGFloat(point.avgMeetingMinutes / maxTotal)

                            VStack(spacing: 4) {
                                ZStack(alignment: .bottom) {
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(
                                            isPeak
                                                ? Color.indigo.opacity(contrast == .increased ? 0.16 : 0.08)
                                                : Color.primary.opacity(contrast == .increased ? 0.08 : 0.035)
                                        )
                                        .frame(height: chartHeight)

                                    VStack(spacing: 1) {
                                        if meetingH >= 1.5 {
                                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                                .fill(Color.blue.opacity(0.82))
                                                .frame(height: max(2, meetingH))
                                        }
                                        if generalH >= 1.5 {
                                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                                .fill(Color.orange.opacity(0.82))
                                                .frame(height: max(2, generalH))
                                        }
                                        if deepH >= 1.5 {
                                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                                .fill(Color.indigo.opacity(0.90))
                                                .frame(height: max(2, deepH))
                                        }
                                    }
                                    .padding(.horizontal, 1.5)
                                    .padding(.bottom, 1.5)
                                }

                                Text(String(format: "%02d", point.hour))
                                    .font(.system(size: 10, weight: isPeak ? .bold : .regular, design: .monospaced))
                                    .foregroundStyle(isPeak ? .indigo : .secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .help(hourlyTooltip(for: point))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(hourlyTooltip(for: point))
                        }
                    }

                    // Legend (wrapping, color + text, WCAG compliant)
                    SukunFlowLayout(spacing: 14, lineSpacing: 6) {
                        rhythmLegendItem(color: .indigo, label: loc.t("insights.deepFocus", fallback: "Deep Focus"))
                        rhythmLegendItem(color: .orange, label: loc.t("insights.generalDesk", fallback: "General Desk"))
                        rhythmLegendItem(color: .blue, label: loc.t("insights.meetingsLabel", fallback: "Meetings"))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Text(loc.t("insights.learnedEmpty", fallback: "Hourly desk, deep-focus, and meeting rhythms fill in locally as you work."))
                    .font(SukunType.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Transparent science-backed adaptive plan summary
            if coordinator.preferences.adaptToBehavior {
                SukunDivider()

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.orange)
                        Text(loc.t("insights.howAdapts", fallback: "HOW SUKUN ADAPTS RIGHT NOW"))
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "%.2fx", guidance.pacingMultiplier))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }

                    if !guidance.activePlanBadges.isEmpty {
                        SukunFlowLayout(spacing: 6, lineSpacing: 6) {
                            ForEach(Array(guidance.activePlanBadges.prefix(3)), id: \.self) { badge in
                                SukunBadge(text: badge, tint: .orange)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text(loc.t("insights.baselineCadence", fallback: "Baseline cadence active — stretches bias standing resets post-lunch (12:30–15:00) and gentle decompression after 20+ min calls."))
                            .font(SukunType.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func rhythmLegendItem(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2)
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
                .font(SukunType.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func localizedTimeBucket(_ bucket: TimeOfDayBucket) -> String {
        switch bucket {
        case .morning: return loc.t("insights.timeMorning", fallback: "Morning")
        case .midday: return loc.t("insights.timeMidday", fallback: "Midday")
        case .afternoon: return loc.t("insights.timeAfternoon", fallback: "Afternoon")
        case .evening: return loc.t("insights.timeEvening", fallback: "Evening")
        }
    }

    private func hourlyTooltip(for point: HourlyRhythmPoint) -> String {
        let hourText = String(format: "%02d:00–%02d:00", point.hour, (point.hour + 1) % 24)
        let deep = Int(point.avgDeepFocusMinutes.rounded())
        let general = Int(point.avgGeneralDeskMinutes.rounded())
        let meetings = Int(point.avgMeetingMinutes.rounded())
        return "\(hourText) · \(loc.t("insights.deepFocus", fallback: "Deep Focus")) \(deep)m · \(loc.t("insights.generalDesk", fallback: "Desk")) \(general)m · \(loc.t("insights.meetingsLabel", fallback: "Meetings")) \(meetings)m"
    }

    private func formatCompactDuration(minutes: Int) -> String {
        guard minutes > 0 else { return "0m" }
        let h = minutes / 60
        let m = minutes % 60
        if h == 0 { return "\(m)m" }
        if m == 0 { return "\(h)h" }
        return "\(h)h \(m)m"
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
                        .minimumScaleFactor(0.85)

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
                Text("")
                    .font(SukunType.captionMedium)
                    .foregroundStyle(.secondary)
                    .frame(width: 56, alignment: .leading)

                ForEach(PrayerName.obligatoryPrayers) { prayer in
                    Text(ContentText.prayerName(prayer))
                        .font(SukunType.captionMedium)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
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

            Text(loc.t("insights.prayerBody", fallback: "Stored privately on this Mac only — quiet personal reflection, never scored."))
                .font(SukunType.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
    }

    // MARK: - Apple FoundationModels On-Device Reflection & Coach

    private var reflectionAndCoachCard: some View {
        SukunCard {
            HStack(alignment: .center, spacing: SukunSpace.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    SukunEyebrow(text: loc.t("insights.coachEyebrow", fallback: "SUKUN COACH"))
                    Label(coordinator.coachAvailability.label, systemImage: "sparkles")
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: SukunSpace.xs)

                if !coordinator.coachMessages.isEmpty {
                    Button(loc.t("common.refresh", fallback: "New Chat")) {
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

            SukunFlowLayout(spacing: 6, lineSpacing: 6) {
                quickChip(loc.t("insights.coachChipStretch", fallback: "What should I stretch?"))
                quickChip(loc.t("insights.coachChipPlan", fallback: "Plan my afternoon"))
                quickChip(loc.t("insights.coachChipNeck", fallback: "Why does my neck ache?"))
                if coordinator.preferences.prayer.isEnabled {
                    quickChip(loc.t("insights.coachNextPrayer", fallback: "Next prayer?"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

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
                TextField(loc.t("insights.coachInputPlaceholder", fallback: "Ask on-device coach…"), text: $coachInput)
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
                        Text("…")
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
