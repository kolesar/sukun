import SukunCore
import SwiftUI

/// Calm glanceable home organism for the Sukun dashboard built with Atomic Design components.
struct OverviewTabView: View {
    @Bindable var coordinator: AppCoordinator
    var onOpenSection: ((DashboardSection) -> Void)? = nil

    @Environment(\.colorSchemeContrast) private var contrast
    @State private var isRequestingCalendar: Bool = false

    private var loc: LocalizationController { coordinator.localization }

    private var statusColor: Color {
        switch coordinator.mode {
        case .working: return .green
        case .deferredInMeeting: return .blue
        case .away: return .yellow
        case .waitingForTypingLull, .nudgePending, .inBreak: return .orange
        case .offDuty: return .gray
        }
    }

    private var walkingExercise: Exercise {
        ExerciseLibrary.exercise(withID: "circulation-walk") ?? ExerciseLibrary.exercises[0]
    }

    private var dailyFact: HealthFact {
        let dayIndex = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 0
        let all = HealthFactLibrary.facts
        return all[dayIndex % max(1, all.count)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SukunSpace.lg) {
            if let prompt = coordinator.integrations.appleCalendarPermissionPrompt(preferences: coordinator.preferences) {
                calendarPermissionBanner(prompt)
            }

            heroStatusCard
            todayMetricsSection
            quickResetsCard

            if coordinator.preferences.prayer.isEnabled {
                prayerSummaryCard
            }

            weekAndEvidenceCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func calendarPermissionBanner(_ prompt: AppleCalendarPermissionPrompt) -> some View {
        switch prompt {
        case .requestAccess:
            SukunInlineBanner(
                symbol: "calendar.badge.clock",
                title: loc.t("calendarBanner.requestTitle", fallback: "Connect Apple Calendar to protect your meetings"),
                subtitle: loc.t("calendarBanner.requestSub", fallback: "Grant local read-only access so Sukun automatically yields to calls and schedules breaks around meeting blocks."),
                tint: .blue,
                actionLabel: loc.t("calendarBanner.allowAction", fallback: "Allow Access"),
                isBusy: isRequestingCalendar,
                onAction: {
                    isRequestingCalendar = true
                    Task {
                        await coordinator.requestCalendarAccessAndRefresh()
                        isRequestingCalendar = false
                    }
                }
            )
        case .openSystemSettings:
            SukunInlineBanner(
                symbol: "calendar.badge.exclamationmark",
                title: loc.t("calendarBanner.disabledTitle", fallback: "Apple Calendar access is turned off in macOS"),
                subtitle: loc.t("calendarBanner.disabledSub", fallback: "Enable Sukun under System Settings → Privacy & Security → Calendars so meeting-aware breaks and insights work."),
                tint: .orange,
                actionLabel: loc.t("calendarBanner.settingsAction", fallback: "Open Settings"),
                onAction: {
                    coordinator.integrations.openCalendarPrivacySettings()
                }
            )
        }
    }

    // MARK: - Live Status & Sitting Bout

    private var heroStatusCard: some View {
        let sittingMins = Int(coordinator.stats.continuousSittingSeconds / 60)
        let capMins = max(1, coordinator.preferences.maxContinuousSittingMinutes)
        let sittingRatio = min(1.0, Double(sittingMins) / Double(capMins))
        let sittingTint: Color = sittingMins >= 60 ? .red : (sittingMins >= 30 ? .orange : .green)

        return SukunCard(accentColor: statusColor) {
            HStack(alignment: .center, spacing: SukunSpace.sm) {
                SukunStatusDot(color: statusColor, pulse: coordinator.mode == .working)
                SukunEyebrow(text: loc.t("overview.rightNow", fallback: "RIGHT NOW"), color: .secondary)
                Spacer()
                SukunBadge(
                    text: ContentText.workCategory(coordinator.currentWorkContext.category),
                    symbol: "laptopcomputer",
                    tint: .secondary
                )
            }

            HStack(alignment: .firstTextBaseline, spacing: SukunSpace.md) {
                VStack(alignment: .leading, spacing: SukunSpace.xxs) {
                    Text(SettingsFormatters.stretchCountdown(coordinator.secondsUntilNextStretch))
                        .font(SukunType.metricLarge)
                        .foregroundStyle(.primary)
                    Text("\(coordinator.mode.statusTitle) · \(loc.t("status.untilNextReset", fallback: "until next reset"))")
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: SukunSpace.xxs) {
                    Text("\(sittingMins) / \(capMins) min")
                        .font(SukunType.metricSmall)
                        .foregroundStyle(sittingMins >= 60 ? .orange : .primary)
                    Text(loc.t("overview.sittingBouts", fallback: "Sitting bout"))
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                }
            }

            ProgressView(value: sittingRatio)
                .tint(sittingTint)

            if let banner = coordinator.integrations.scheduleInsight.summaryBanner {
                Label(banner, systemImage: "calendar.badge.clock")
                    .font(SukunType.captionMedium)
                    .foregroundStyle(.blue)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(loc.t("overview.yieldNote", fallback: "Sukun yields to calls, presentations, and Focus automatically."))
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(alignment: .center, spacing: SukunSpace.sm) {
                SukunFlowLayout(spacing: SukunSpace.sm, lineSpacing: SukunSpace.sm) {
                    Button {
                        coordinator.triggerStretchNow()
                    } label: {
                        Label(loc.t("dashboard.takeBreak", fallback: "Take a break"), systemImage: "figure.cooldown")
                            .font(SukunType.bodyMedium)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)

                    if coordinator.isManuallyPaused {
                        Button(loc.t("common.resume", fallback: "Resume")) {
                            coordinator.clearManualPause()
                        }
                        .font(SukunType.bodyMedium)
                        .buttonStyle(.bordered)
                    } else {
                        Button(loc.t("dashboard.pause45", fallback: "Pause 45m")) {
                            coordinator.pauseFor(minutes: 45)
                        }
                        .font(SukunType.bodyMedium)
                        .buttonStyle(.bordered)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if coordinator.preferences.globalShortcutEnabled {
                    SukunKeyCap(label: "⌃⌥B")
                        .help(loc.t("general.shortcut", fallback: "Global shortcut"))
                }
            }
        }
    }

    // MARK: - Today's Tiles

    private var todayMetricsSection: some View {
        VStack(alignment: .leading, spacing: SukunSpace.sm) {
            SukunEyebrow(text: loc.t("overview.today", fallback: "TODAY"))

            HStack(spacing: SukunSpace.md) {
                SukunStatTile(
                    label: loc.t("overview.breaks", fallback: "Breaks"),
                    value: "\(coordinator.stats.stretchesCompleted)",
                    detail: loc.t("breakKind.microStretch", fallback: "Micro-Stretch Break"),
                    tint: .orange
                )
                SukunStatTile(
                    label: loc.t("overview.eyeReset", fallback: "Eye reset"),
                    value: "\(coordinator.stats.eyeResetsCompleted)",
                    detail: "20-20-20",
                    tint: .cyan
                )
                SukunStatTile(
                    label: loc.t("overview.natural", fallback: "Natural"),
                    value: "\(coordinator.stats.naturalBreaksCredited)",
                    detail: loc.t("status.awayCredited", fallback: "Away · break credited"),
                    tint: .green
                )
            }
        }
    }

    // MARK: - Quick Resets

    private var quickResetsCard: some View {
        SukunCard {
            SukunEyebrow(text: loc.t("overview.quickResets", fallback: "QUICK RESETS"))

            HStack(spacing: SukunSpace.sm) {
                quickResetButton(
                    symbol: "figure.cooldown",
                    title: loc.t("overview.microStretch", fallback: "Micro-stretch"),
                    subtitle: loc.t("overview.microStretchSub", fallback: "Seated neck, shoulders, wrists"),
                    tint: .orange
                ) {
                    coordinator.triggerStretchNow()
                }

                quickResetButton(
                    symbol: "figure.walk",
                    title: loc.t("overview.circulationWalk", fallback: "Circulation walk"),
                    subtitle: loc.t("overview.circulationWalkSub", fallback: "Interrupt the sitting bout"),
                    tint: .green
                ) {
                    coordinator.triggerExerciseNow(walkingExercise)
                }

                quickResetButton(
                    symbol: "eye.fill",
                    title: loc.t("overview.eyeReset", fallback: "Eye reset"),
                    subtitle: loc.t("overview.eyeResetSub", fallback: "20-20-20 tear-film reset"),
                    tint: .cyan
                ) {
                    coordinator.triggerEyeResetNow()
                }
            }
        }
    }

    private func quickResetButton(
        symbol: String,
        title: String,
        subtitle: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: SukunSpace.xs) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(SukunType.cardTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(SukunSpace.md)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: SukunRadius.control, style: .continuous)
                    .fill(tint.opacity(contrast == .increased ? 0.16 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: SukunRadius.control, style: .continuous)
                    .strokeBorder(tint.opacity(contrast == .increased ? 0.45 : 0.20), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Compact Prayer Summary

    private var prayerSummaryCard: some View {
        let status = coordinator.prayer.status

        return SukunCard(accentColor: .teal) {
            HStack(spacing: SukunSpace.sm) {
                SukunEyebrow(text: loc.t("overview.prayerFirst", fallback: "PRAYER FIRST"), color: .teal)
                Spacer()
                if !status.locationLabel.isEmpty {
                    Text(status.locationLabel)
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: SukunSpace.md) {
                    prayerSummaryLead(status: status)
                    Spacer(minLength: SukunSpace.sm)
                    prayerSummaryActions(status: status)
                }

                VStack(alignment: .leading, spacing: SukunSpace.sm) {
                    prayerSummaryLead(status: status)
                    prayerSummaryActions(status: status)
                }
            }
        }
    }

    private func prayerSummaryLead(status: PrayerStatusSnapshot) -> some View {
        HStack(alignment: .center, spacing: SukunSpace.md) {
            Image(systemName: status.nextPrayer?.prayer.sfSymbol ?? "moon.stars.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.teal)

            if let next = status.nextPrayer, let until = status.timeUntilNextPrayer {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(ContentText.prayerName(next.prayer)) · \(SettingsFormatters.prayerClock(next.effectiveTime, preferences: coordinator.preferences.prayer))")
                        .font(SukunType.sectionTitle)
                    Text(loc.f("popover.inCountdown", SettingsFormatters.prayerCountdown(until), fallback: "in \(SettingsFormatters.prayerCountdown(until))"))
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(coordinator.prayer.statusMessage ?? loc.t("common.noScheduleCached", fallback: "No schedule cached yet."))
                    .font(SukunType.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func prayerSummaryActions(status: PrayerStatusSnapshot) -> some View {
        HStack(spacing: SukunSpace.sm) {
            if let current = status.currentWindow,
               !status.completedPrayersToday.contains(current.prayer) {
                Button("\(loc.t("common.mark", fallback: "Mark")) \(ContentText.prayerName(current.prayer))") {
                    coordinator.markPrayerCompleted(current.prayer)
                }
                .font(SukunType.bodyMedium)
                .buttonStyle(.borderedProminent)
                .tint(.teal)
                .fixedSize(horizontal: true, vertical: false)
            }

            if let onOpenSection {
                Button(loc.t("nav.prayerFirst", fallback: "Prayer First")) {
                    onOpenSection(.prayer)
                }
                .font(SukunType.bodyMedium)
                .buttonStyle(.bordered)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    // MARK: - This Week & Evidence

    private var weekAndEvidenceCard: some View {
        let activeDays = coordinator.history.activeMovementDays(inLast: 7)
        let bouts = coordinator.history.sittingBoutTotals(inLast: 7)
        let under30 = bouts[.under30m] ?? 0
        let over60 = bouts[.over60m] ?? 0

        return SukunCard {
            HStack {
                SukunEyebrow(text: loc.t("overview.thisWeek", fallback: "THIS WEEK"))
                Spacer()
                if let onOpenSection {
                    Button(loc.t("nav.insights", fallback: "Insights")) {
                        onOpenSection(.insights)
                    }
                    .font(SukunType.captionMedium)
                    .buttonStyle(.bordered)
                }
            }

            HStack(spacing: SukunSpace.md) {
                SukunStatTile(
                    label: loc.t("overview.movementDays", fallback: "Movement days"),
                    value: loc.f("overview.daysOfWindow", activeDays, 7, fallback: "\(activeDays) of 7 days"),
                    tint: .primary
                )
                SukunStatTile(
                    label: loc.t("overview.sittingBouts", fallback: "Sitting bouts"),
                    value: over60 == 0
                        ? loc.t("overview.sittingQualityClear", fallback: "No 60m+ unbroken blocks")
                        : loc.f("overview.sittingQualityMixed", under30, over60, fallback: "\(under30) short · \(over60) long sits"),
                    tint: over60 == 0 ? .green : .orange
                )
            }

            SukunDivider()

            VStack(alignment: .leading, spacing: SukunSpace.xxs) {
                Text(ContentText.healthFactText(dailyFact))
                    .font(SukunType.callout)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(dailyFact.source)
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
