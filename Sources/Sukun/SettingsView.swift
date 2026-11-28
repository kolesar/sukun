import AppKit
import SukunCore
import SwiftUI

enum SettingsLayout {
    static let width: CGFloat = 360
    static let height: CGFloat = 460
    static var popoverSize: NSSize { NSSize(width: width, height: height) }
}

/// Slim, glanceable menu-bar popover for daily telemetry, 1-click actions, and quick Coach check-ins.
/// Full configuration, Exercise Library, and 7/30-day Insights live in the dedicated Settings window.
struct SettingsView: View {
    @Bindable var coordinator: AppCoordinator
    var onOpenDashboard: ((DashboardSection) -> Void)? = nil

    @State private var coachPromptText: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection

            Divider()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 11) {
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

            Divider()

            footerSection
        }
        .frame(width: SettingsLayout.width, height: SettingsLayout.height, alignment: .topLeading)
        .clipped()
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Sukun")
                    .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                HStack(spacing: 6) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 7, height: 7)
                    Text(coordinator.mode.statusTitle)
                        .font(.system(size: 11, design: .rounded))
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

    // MARK: - Live Telemetry

    private var telemetryCard: some View {
        let sittingMins = Int(coordinator.stats.continuousSittingSeconds / 60)
        let capMins = max(1, coordinator.preferences.maxContinuousSittingMinutes)
        let sittingRatio = min(1.0, Double(sittingMins) / Double(capMins))
        let sittingTint: Color = sittingMins >= 60 ? .orange : (sittingMins >= 30 ? .yellow : .green)

        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Next stretch")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(SettingsFormatters.stretchCountdown(coordinator.secondsUntilNextStretch))
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text("Sitting bout")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("\(sittingMins) / \(capMins) min")
                        .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(sittingMins >= 60 ? .orange : .primary)
                }
            }

            ProgressView(value: sittingRatio)
                .tint(sittingTint)

            HStack(spacing: 8) {
                StatBadge(title: "Stretches", value: "\(coordinator.stats.stretchesCompleted)", icon: "figure.cooldown")
                StatBadge(title: "Eyes", value: "\(coordinator.stats.eyeResetsCompleted)", icon: "eye.fill")
                StatBadge(title: "Away", value: "\(coordinator.stats.naturalBreaksCredited)", icon: "cup.and.saucer.fill")
            }

            if let banner = coordinator.integrations.scheduleInsight.summaryBanner {
                Label(banner, systemImage: "calendar.badge.clock")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.blue)
                    .lineLimit(2)
            }
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 12).fill(.quaternary.opacity(0.48)))
    }

    // MARK: - Compact Prayer Banner

    private var compactPrayerCard: some View {
        let status = coordinator.prayer.status

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Image(systemName: status.nextPrayer?.prayer.sfSymbol ?? "moon.stars.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.teal)

                if let next = status.nextPrayer, let until = status.timeUntilNextPrayer {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(next.prayer.displayName) · \(SettingsFormatters.prayerClock(next.effectiveTime, preferences: coordinator.preferences.prayer))")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                        Text("in \(SettingsFormatters.prayerCountdown(until)) · \(status.locationLabel)")
                            .font(.system(size: 10.5, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                } else {
                    Text(coordinator.prayer.statusMessage ?? "Prayer First active")
                        .font(.system(size: 11.5, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)

                if let current = status.currentWindow,
                   !status.completedPrayersToday.contains(current.prayer) {
                    Button("Mark \(current.prayer.displayName)") {
                        coordinator.markPrayerCompleted(current.prayer)
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)
                } else {
                    Button("Times") {
                        onOpenDashboard?(.prayer)
                    }
                    .font(.system(size: 10.5))
                    .buttonStyle(.bordered)
                }
            }

            if let current = status.currentWindow, let remaining = status.timeRemainingInCurrentWindow {
                let isDone = status.completedPrayersToday.contains(current.prayer)
                HStack {
                    Label(
                        isDone ? "\(current.prayer.displayName) prayed" : "\(current.prayer.displayName) active",
                        systemImage: isDone ? "checkmark.circle.fill" : "clock.fill"
                    )
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isDone ? .green : .teal)
                    Spacer()
                    Text("ends in \(SettingsFormatters.prayerCountdown(remaining))")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(.teal.opacity(0.09)))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(.teal.opacity(0.20), lineWidth: 1)
        )
    }

    // MARK: - Quick Actions

    private var quickActionsSection: some View {
        VStack(spacing: 7) {
            HStack(spacing: 7) {
                Button {
                    coordinator.triggerStretchNow()
                } label: {
                    Label("Stretch Now", systemImage: "figure.cooldown")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)

                Button {
                    coordinator.triggerEyeResetNow()
                } label: {
                    Label("20-20-20", systemImage: "eye")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            HStack(spacing: 7) {
                if coordinator.isManuallyPaused {
                    Button {
                        coordinator.clearManualPause()
                    } label: {
                        Text("Resume Now")
                            .font(.system(size: 11.5))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button {
                        coordinator.pauseFor(minutes: 60)
                    } label: {
                        Text("Pause 1h")
                            .font(.system(size: 11.5))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }

                Button {
                    coordinator.resetTimers()
                } label: {
                    Text("Reset")
                        .font(.system(size: 11.5))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    // MARK: - Quick Coach Check-In

    private var quickCoachSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                coachQuickChip("Sore neck")
                coachQuickChip("Eye relief")
                coachQuickChip("Busy 30m")
                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                TextField("Ask coach…", text: $coachPromptText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
                    .onSubmit { submitCoachPrompt() }

                Button {
                    submitCoachPrompt()
                } label: {
                    if coordinator.isAskingCoach {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 10.5))
                    }
                }
                .buttonStyle(.bordered)
                .disabled(coachPromptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || coordinator.isAskingCoach)
            }

            if let reply = coordinator.coachChatReply, !reply.isEmpty {
                Text(reply)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary.opacity(0.45)))
            }
        }
    }

    private func coachQuickChip(_ text: String) -> some View {
        Button(text) {
            Task { await coordinator.askCoach(text) }
        }
        .font(.system(size: 10.5, design: .rounded))
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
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
                onOpenDashboard?(.insights)
            } label: {
                Label("Insights", systemImage: "chart.bar.xaxis")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)

            Button {
                onOpenDashboard?(.general)
            } label: {
                Label("Settings…", systemImage: "gearshape")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)

            Spacer(minLength: 4)

            Button("Quit") {
                NSApp.terminate(nil)
            }
            .font(.system(size: 11, weight: .medium))
            .buttonStyle(.plain)
            .foregroundStyle(.red.opacity(0.82))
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
