import SukunCore
import SwiftUI

/// Lightweight 3-step first-run onboarding welcoming new users with calm defaults.
struct OnboardingView: View {
    @Bindable var coordinator: AppCoordinator
    let onFinish: () -> Void

    @State private var step: Int = 0
    @State private var isRequestingCalendar: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { idx in
                        Capsule()
                            .fill(idx <= step ? Color.orange : Color.secondary.opacity(0.22))
                            .frame(width: idx == step ? 28 : 10, height: 5)
                            .animation(.easeInOut(duration: 0.2), value: step)
                    }
                }
                .padding(.top, 20)

                Text(stepTitle)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .padding(.top, 8)

                Text(stepSubtitle)
                    .font(.system(size: 12.5, design: .rounded))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)

            Divider()

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 14) {
                    switch step {
                    case 0:
                        rhythmStep
                    case 1:
                        prayerStep
                    default:
                        calendarStep
                    }
                }
                .padding(24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            HStack {
                if step > 0 {
                    Button("Back") {
                        withAnimation(.easeInOut(duration: 0.2)) { step -= 1 }
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button("Skip Setup") {
                        completeOnboarding()
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }

                Spacer()

                if step < 2 {
                    Button("Continue") {
                        withAnimation(.easeInOut(duration: 0.2)) { step += 1 }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                } else {
                    Button("Start with Sukun") {
                        completeOnboarding()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
        }
        .frame(width: 500, height: 460)
    }

    private var stepTitle: String {
        switch step {
        case 0: return "Welcome to Sukun"
        case 1: return "Prayer First (Optional)"
        default: return "Stay Quiet in Meetings"
        }
    }

    private var stepSubtitle: String {
        switch step {
        case 0: return "Calm, context-aware micro-stretches that wait for natural pauses instead of interrupting your flow."
        case 1: return "Optionally coordinate daily prayer windows and serene breath-synced Dhikr right alongside your work rhythm."
        default: return "Connect Apple Calendar with zero sign-in so Google, iCloud, and Exchange meetings automatically pause reminders."
        }
    }

    // MARK: - Step 1: Work Rhythm

    private var rhythmStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            GroupBox("Work Schedule") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Stretch every")
                            .font(.system(size: 12.5))
                        Spacer()
                        Stepper(
                            "\(coordinator.preferences.microBreakIntervalMinutes) min",
                            value: coordinator.binding(\.microBreakIntervalMinutes),
                            in: 15...90,
                            step: 5
                        )
                        .font(.system(size: 12, design: .monospaced))
                    }

                    HStack {
                        Text("Active hours")
                            .font(.system(size: 12.5))
                        Spacer()
                        Picker("", selection: Binding(
                            get: { coordinator.preferences.startHour },
                            set: { val in
                                coordinator.updatePreferences { prefs in
                                    prefs.startHour = val
                                    if prefs.endHour <= val { prefs.endHour = min(23, val + 1) }
                                }
                            }
                        )) {
                            ForEach(5..<22, id: \.self) { h in
                                Text(String(format: "%02d:00", h)).tag(h)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 76)

                        Text("–").foregroundStyle(.secondary)

                        Picker("", selection: Binding(
                            get: { coordinator.preferences.endHour },
                            set: { val in
                                coordinator.updatePreferences { prefs in
                                    prefs.endHour = val
                                    if prefs.startHour >= val { prefs.startHour = max(5, val - 1) }
                                }
                            }
                        )) {
                            ForEach(6..<24, id: \.self) { h in
                                Text(String(format: "%02d:00", h)).tag(h)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 76)
                    }

                    Toggle("20-20-20 Eye Resets", isOn: coordinator.binding(\.eyeResetEnabled))
                        .font(.system(size: 12.5))
                }
                .padding(.vertical, 4)
            }

            Label(
                "By default, Sukun shows a gentle corner card and never hijacks your screen unless you choose Start Now.",
                systemImage: "leaf.fill"
            )
            .font(.system(size: 11.5, design: .rounded))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Step 2: Optional Prayer First

    private var prayerStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            GroupBox("Prayer First Schedule") {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Enable Prayer First reminders & Dhikr", isOn: coordinator.binding(\.prayer.isEnabled))
                        .font(.system(size: 12.5, weight: .medium))

                    if coordinator.preferences.prayer.isEnabled {
                        Picker("Schedule Source", selection: coordinator.binding(\.prayer.source)) {
                            ForEach(PrayerScheduleSource.allCases, id: \.self) { source in
                                Text(source.displayName).tag(source)
                            }
                        }
                        .font(.system(size: 12))

                        Toggle(
                            "Show breath-synced Dhikr during stretch breaks",
                            isOn: coordinator.binding(\.prayer.showDhikrInStretchOverlay)
                        )
                        .font(.system(size: 12))

                        Text("You can pick your exact city and customize per-prayer rules anytime in Settings → Prayer First.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("Leave this off if you only want ergonomic stretches and eye resets — you can enable it anytime later.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    // MARK: - Step 3: Calendar & Permissions

    private var calendarStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            GroupBox("Apple Calendar (Google, iCloud & Exchange)") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Sukun reads busy meetings locally via macOS EventKit — no cloud login or OAuth setup required.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack {
                        if coordinator.preferences.useAppleCalendar {
                            Label(coordinator.integrations.appleCalendarStatusText, systemImage: "checkmark.circle.fill")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.green)
                        } else {
                            Button {
                                isRequestingCalendar = true
                                coordinator.updatePreferences { $0.useAppleCalendar = true }
                                Task {
                                    await coordinator.requestCalendarAccessAndRefresh()
                                    isRequestingCalendar = false
                                }
                            } label: {
                                if isRequestingCalendar {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Label("Allow Apple Calendar Access", systemImage: "calendar")
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.blue)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            GroupBox("Startup") {
                Toggle("Launch Sukun at Login", isOn: Binding(
                    get: { coordinator.launchAtLoginEnabled },
                    set: { coordinator.setLaunchAtLogin($0) }
                ))
                .font(.system(size: 12.5))
                .padding(.vertical, 4)
            }
        }
    }

    private func completeOnboarding() {
        coordinator.updatePreferences { $0.hasCompletedOnboarding = true }
        onFinish()
    }
}
