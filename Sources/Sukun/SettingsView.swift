import AppKit
import SukunCore
import SwiftUI

enum SettingsLayout {
    static let width: CGFloat = 372
    static let height: CGFloat = 480
    static var popoverSize: NSSize { NSSize(width: width, height: height) }
}

/// Slim, glanceable menu-bar popover for daily telemetry, 1-click actions, and quick Coach check-ins.
/// Full configuration, Exercise Library, and 7/30-day Insights live in the dedicated Dashboard window.
struct SettingsView: View {
    @Bindable var coordinator: AppCoordinator
    var onOpenDashboard: ((DashboardSection) -> Void)? = nil

    @Environment(\.colorSchemeContrast) private var contrast
    @State private var coachPromptText: String = ""
    @State private var isRequestingCalendar: Bool = false

    private var loc: LocalizationController { coordinator.localization }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection

            SukunDivider()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    if coordinator.updates.hasVisibleUpdate, let update = coordinator.updates.availableUpdate {
                        updateAvailableBanner(update)
                    }

                    if let prompt = coordinator.integrations.appleCalendarPermissionPrompt(preferences: coordinator.preferences) {
                        calendarPermissionBanner(prompt)
                    }

                    telemetryCard

                    if coordinator.preferences.prayer.isEnabled {
                        compactPrayerCard
                    }

                    quickActionsSection
                    quickCoachSection
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            SukunDivider()

            footerSection
        }
        .frame(width: SettingsLayout.width, height: SettingsLayout.height, alignment: .topLeading)
        .clipped()
        .environment(\.layoutDirection, loc.layoutDirection)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(loc.t("app.name", fallback: "Sukun"))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                HStack(spacing: 6) {
                    SukunStatusDot(color: statusColor, size: 7, pulse: false)
                    Text(coordinator.mode.statusTitle)
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            Spacer(minLength: 8)

            Toggle("", isOn: coordinator.binding(\.isEnabled))
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var statusColor: Color {
        switch coordinator.mode {
        case .working: return .green
        case .deferredInMeeting: return .blue
        case .away: return .yellow
        case .waitingForTypingLull, .nudgePending, .inBreak: return .orange
        case .offDuty: return .gray
        }
    }

    // MARK: - Update Banner

    private func updateAvailableBanner(_ update: AvailableUpdate) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 1) {
                Text("Sukun \(update.displayVersion) available")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text("Review release notes & update")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button("Update") {
                onOpenDashboard?(.about)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)

            Button {
                coordinator.updates.dismissBannerForSession()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Dismiss for now")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(contrast == .increased ? 0.18 : 0.11))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.orange.opacity(contrast == .increased ? 0.55 : 0.28), lineWidth: 1)
        )
    }

    // MARK: - Calendar Permission Banner

    @ViewBuilder
    private func calendarPermissionBanner(_ prompt: AppleCalendarPermissionPrompt) -> some View {
        switch prompt {
        case .requestAccess:
            SukunInlineBanner(
                symbol: "calendar.badge.clock",
                title: loc.t("calendarBanner.compactRequestTitle", fallback: "Allow Apple Calendar access"),
                subtitle: loc.t("calendarBanner.compactRequestSub", fallback: "Yield to meetings & track daily call rhythm"),
                tint: .blue,
                actionLabel: loc.t("calendarBanner.compactAllow", fallback: "Allow"),
                isBusy: isRequestingCalendar,
                compact: true,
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
                title: loc.t("calendarBanner.compactDisabledTitle", fallback: "Calendar permission disabled"),
                subtitle: loc.t("calendarBanner.compactDisabledSub", fallback: "Enable Sukun in macOS Privacy → Calendars"),
                tint: .orange,
                actionLabel: loc.t("calendarBanner.compactSettings", fallback: "Settings"),
                compact: true,
                onAction: {
                    coordinator.integrations.openCalendarPrivacySettings()
                }
            )
        }
    }

    // MARK: - Live Telemetry

    private var telemetryCard: some View {
        let sittingMins = Int(coordinator.stats.continuousSittingSeconds / 60)
        let capMins = max(1, coordinator.preferences.maxContinuousSittingMinutes)
        let sittingRatio = min(1.0, Double(sittingMins) / Double(capMins))
        let sittingTint: Color = sittingMins >= 60 ? .orange : (sittingMins >= 30 ? .yellow : .green)

        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(loc.t("status.untilNextReset", fallback: "Next stretch"))
                        .font(SukunType.captionMedium)
                        .foregroundStyle(.secondary)
                    Text(SettingsFormatters.stretchCountdown(coordinator.secondsUntilNextStretch))
                        .font(SukunType.metricMedium)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(loc.t("overview.sittingBouts", fallback: "Sitting bout"))
                        .font(SukunType.captionMedium)
                        .foregroundStyle(.secondary)
                    Text("\(sittingMins) / \(capMins) min")
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(sittingMins >= 60 ? .orange : .primary)
                }
            }

            ProgressView(value: sittingRatio)
                .tint(sittingTint)

            HStack(spacing: 8) {
                StatBadge(title: loc.t("overview.breaks", fallback: "Breaks"), value: "\(coordinator.stats.stretchesCompleted)", icon: "figure.cooldown")
                StatBadge(title: loc.t("overview.eyeReset", fallback: "Eyes"), value: "\(coordinator.stats.eyeResetsCompleted)", icon: "eye.fill")
                StatBadge(title: loc.t("overview.natural", fallback: "Away"), value: "\(coordinator.stats.naturalBreaksCredited)", icon: "cup.and.saucer.fill")
            }

            if let banner = coordinator.integrations.scheduleInsight.summaryBanner {
                Label(banner, systemImage: "calendar.badge.clock")
                    .font(SukunType.captionMedium)
                    .foregroundStyle(.blue)
                    .lineLimit(2)
            }
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: SukunRadius.card, style: .continuous)
                .fill(.quaternary.opacity(contrast == .increased ? 0.72 : 0.48))
        )
        .overlay(
            RoundedRectangle(cornerRadius: SukunRadius.card, style: .continuous)
                .strokeBorder(SukunColor.cardBorder(contrast: contrast), lineWidth: 1)
        )
    }

    // MARK: - Compact Prayer Banner

    private var compactPrayerCard: some View {
        let status = coordinator.prayer.status

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Image(systemName: status.nextPrayer?.prayer.sfSymbol ?? "moon.stars.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.teal)

                if let next = status.nextPrayer, let until = status.timeUntilNextPrayer {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(ContentText.prayerName(next.prayer)) · \(SettingsFormatters.prayerClock(next.effectiveTime, preferences: coordinator.preferences.prayer))")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                        Text("\(loc.f("popover.inCountdown", SettingsFormatters.prayerCountdown(until), fallback: "in \(SettingsFormatters.prayerCountdown(until))")) · \(status.locationLabel)")
                            .font(SukunType.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                } else {
                    Text(coordinator.prayer.statusMessage ?? loc.t("nav.prayerFirst", fallback: "Prayer First"))
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)

                if let current = status.currentWindow,
                   !status.completedPrayersToday.contains(current.prayer) {
                    Button("\(loc.t("common.mark", fallback: "Mark")) \(ContentText.prayerName(current.prayer))") {
                        coordinator.markPrayerCompleted(current.prayer)
                    }
                    .font(SukunType.captionMedium)
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)
                } else {
                    Button(loc.t("nav.prayerFirst", fallback: "Times")) {
                        onOpenDashboard?(.prayer)
                    }
                    .font(SukunType.captionMedium)
                    .buttonStyle(.bordered)
                }
            }

            if let current = status.currentWindow, let remaining = status.timeRemainingInCurrentWindow {
                let isDone = status.completedPrayersToday.contains(current.prayer)
                HStack {
                    Label(
                        isDone ? "\(ContentText.prayerName(current.prayer)) ✓" : ContentText.prayerName(current.prayer),
                        systemImage: isDone ? "checkmark.circle.fill" : "clock.fill"
                    )
                    .font(SukunType.captionMedium)
                    .foregroundStyle(isDone ? .green : .teal)
                    Spacer()
                    Text(loc.f("prayerHud.left", SettingsFormatters.prayerCountdown(remaining), fallback: "\(SettingsFormatters.prayerCountdown(remaining)) left"))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: SukunRadius.card, style: .continuous).fill(.teal.opacity(0.09)))
        .overlay(
            RoundedRectangle(cornerRadius: SukunRadius.card, style: .continuous)
                .stroke(.teal.opacity(contrast == .increased ? 0.5 : 0.24), lineWidth: 1)
        )
    }

    // MARK: - Quick Actions

    private var quickActionsSection: some View {
        VStack(spacing: 7) {
            HStack(spacing: 7) {
                Button {
                    coordinator.triggerStretchNow()
                } label: {
                    Label(loc.t("popover.takeBreak", fallback: "Stretch Now"), systemImage: "figure.cooldown")
                        .font(SukunType.captionMedium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)

                Button {
                    coordinator.triggerEyeResetNow()
                } label: {
                    Label("20-20-20", systemImage: "eye")
                        .font(SukunType.captionMedium)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            HStack(spacing: 7) {
                if coordinator.isManuallyPaused {
                    Button {
                        coordinator.clearManualPause()
                    } label: {
                        Text(loc.t("common.resume", fallback: "Resume"))
                            .font(SukunType.captionMedium)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button {
                        coordinator.pauseFor(minutes: 45)
                    } label: {
                        Text(loc.t("dashboard.pause45", fallback: "Pause 45m"))
                            .font(SukunType.captionMedium)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }

                Button {
                    coordinator.resetTimers()
                } label: {
                    Text(loc.t("common.refresh", fallback: "Reset"))
                        .font(SukunType.captionMedium)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    // MARK: - Quick Coach Check-In

    private var quickCoachSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SukunFlowLayout(spacing: 6, lineSpacing: 6) {
                coachQuickChip(loc.t("insights.coachChipStretch", fallback: "What to stretch?"))
                coachQuickChip("20-20-20")
                coachQuickChip(loc.t("insights.coachChipPlan", fallback: "Plan my afternoon"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                TextField(loc.t("insights.coachInputPlaceholder", fallback: "Ask on-device coach…"), text: $coachPromptText)
                    .textFieldStyle(.roundedBorder)
                    .font(SukunType.caption)
                    .onSubmit { submitCoachPrompt() }

                Button {
                    submitCoachPrompt()
                } label: {
                    if coordinator.isAskingCoach {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 12))
                    }
                }
                .buttonStyle(.bordered)
                .disabled(coachPromptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || coordinator.isAskingCoach)
            }

            if let reply = coordinator.coachChatReply, !reply.isEmpty {
                Text(reply)
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: SukunRadius.chip).fill(.quaternary.opacity(0.45)))
            }
        }
    }

    private func coachQuickChip(_ text: String) -> some View {
        Button(text) {
            Task { await coordinator.askCoach(text) }
        }
        .font(SukunType.caption)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(.quaternary.opacity(0.65)))
        .buttonStyle(.plain)
        .disabled(coordinator.isAskingCoach)
    }

    private func submitCoachPrompt() {
        let prompt = coachPromptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        coachPromptText = ""
        Task { await coordinator.askCoach(prompt) }
    }

    // MARK: - Footer

    private var footerSection: some View {
        HStack(spacing: 10) {
            Button {
                onOpenDashboard?(.overview)
            } label: {
                Label(loc.t("popover.dashboard", fallback: "Dashboard"), systemImage: "sun.horizon")
                    .font(SukunType.captionMedium)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)

            Button {
                onOpenDashboard?(.general)
            } label: {
                Label(loc.t("nav.general", fallback: "General"), systemImage: "gearshape")
                    .font(SukunType.captionMedium)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)

            Spacer(minLength: 4)

            Button(loc.t("common.quit", fallback: "Quit")) {
                NSApp.terminate(nil)
            }
            .font(SukunType.captionMedium)
            .buttonStyle(.plain)
            .foregroundStyle(.red.opacity(0.85))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

#Preview("Slim Menu Bar Popover") {
    let coord = AppCoordinator()
    coord.preferences.prayer.isEnabled = true
    return SettingsView(coordinator: coord)
}
