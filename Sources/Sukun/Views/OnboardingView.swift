import SukunCore
import SwiftUI

/// Lightweight 3-step first-run onboarding welcoming new users with language selection and calm defaults.
struct OnboardingView: View {
    @Bindable var coordinator: AppCoordinator
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: Int = 0
    @State private var isRequestingCalendar: Bool = false

    private var loc: LocalizationController { coordinator.localization }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { idx in
                        Capsule()
                            .fill(idx <= step ? Color.orange : Color.secondary.opacity(0.24))
                            .frame(width: idx == step ? 28 : 10, height: 5)
                            .animation(SukunMotion.standard(reduceMotion: reduceMotion), value: step)
                    }
                }
                .padding(.top, 20)

                Text(stepTitle)
                    .font(SukunType.pageTitle)
                    .padding(.top, 8)

                Text(stepSubtitle)
                    .font(SukunType.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)

            SukunDivider()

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

            SukunDivider()

            HStack {
                if step > 0 {
                    Button(loc.t("common.back", fallback: "Back")) {
                        if reduceMotion {
                            step -= 1
                        } else {
                            withAnimation(.easeInOut(duration: 0.2)) { step -= 1 }
                        }
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button(loc.t("common.skip", fallback: "Skip")) {
                        completeOnboarding()
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }

                Spacer()

                if step < 2 {
                    Button(loc.t("common.continue", fallback: "Continue")) {
                        if reduceMotion {
                            step += 1
                        } else {
                            withAnimation(.easeInOut(duration: 0.2)) { step += 1 }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                } else {
                    Button(loc.t("onboarding.start", fallback: "Start Sukun")) {
                        completeOnboarding()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
        }
        .frame(width: 520, height: 500)
        .environment(\.layoutDirection, loc.layoutDirection)
    }

    private var stepTitle: String {
        switch step {
        case 0: return loc.t("onboarding.welcomeTitle", fallback: "A quieter way to sit at a desk.")
        case 1: return loc.t("onboarding.prayerTitle", fallback: "Prayer, if you want it.")
        default: return loc.t("calendars.subtitle", fallback: "Stay Quiet in Meetings")
        }
    }

    private var stepSubtitle: String {
        switch step {
        case 0: return loc.t("onboarding.welcomeBody", fallback: "Sukun notices when you have been still for too long — and offers a gentle, specific reset instead of a scolding alarm.")
        case 1: return loc.t("onboarding.prayerBody", fallback: "Prayer First can defer stretches before Salah, remind you when a window opens, and place a Dhikr line in the breathing overlay.")
        default: return "Connect Apple Calendar with zero sign-in so Google, iCloud, and Exchange meetings automatically pause reminders."
        }
    }

    // MARK: - Step 1: Language & Work Rhythm

    private var rhythmStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            SukunCard {
                SukunSettingRow(
                    title: loc.t("onboarding.languageLabel", fallback: "Language"),
                    subtitle: loc.t("onboarding.languageHint", fallback: "Choose the language for the interface.")
                ) {
                    Picker("", selection: coordinator.binding(\.appLanguage)) {
                        Text(loc.t("general.followSystem", fallback: "Follow system"))
                            .tag(AppLanguages.systemCode)
                        Divider()
                        ForEach(AppLanguages.all) { lang in
                            Text(lang.pickerLabel).tag(lang.code)
                        }
                    }
                    .labelsHidden()
                    .frame(minWidth: 185, maxWidth: 225)
                }
            }

            SukunCard {
                SukunEyebrow(text: loc.t("onboarding.rhythmTitle", fallback: "SET YOUR RHYTHM"))

                HStack {
                    Text(loc.t("onboarding.interval", fallback: "Micro-break interval"))
                        .font(SukunType.body)
                    Spacer()
                    Stepper(
                        loc.f("onboarding.minValue", coordinator.preferences.microBreakIntervalMinutes, fallback: "\(coordinator.preferences.microBreakIntervalMinutes) min"),
                        value: coordinator.binding(\.microBreakIntervalMinutes),
                        in: 15...90,
                        step: 5
                    )
                    .font(.system(size: 12.5, design: .monospaced))
                }

                HStack {
                    Text(loc.t("onboarding.workHours", fallback: "Work hours"))
                        .font(SukunType.body)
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
                    .frame(width: 80)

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
                    .frame(width: 80)
                }

                Toggle(loc.t("general.eyeResets", fallback: "20-20-20 eye resets"), isOn: coordinator.binding(\.eyeResetEnabled))
                    .font(SukunType.body)
            }

            HStack(spacing: SukunSpace.sm) {
                SukunKeyCap(label: "⌃⌥B")
                Text(loc.t("onboarding.softStartBody", fallback: "Sukun begins with gentle floating cards and never steals focus. Press ⌃⌥B anytime to start a break."))
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Step 2: Optional Prayer First

    private var prayerStep: some View {
        SukunCard {
            Toggle(loc.t("onboarding.enablePrayer", fallback: "Enable Prayer First"), isOn: coordinator.binding(\.prayer.isEnabled))
                .font(SukunType.bodyMedium)

            if coordinator.preferences.prayer.isEnabled {
                Picker(loc.t("onboarding.provider", fallback: "Provider"), selection: coordinator.binding(\.prayer.source)) {
                    ForEach(PrayerScheduleSource.allCases, id: \.self) { source in
                        Text(ContentText.prayerSource(source)).tag(source)
                    }
                }
                .font(SukunType.body)

                Toggle(
                    loc.t("prayerPage.showDhikr", fallback: "Show Dhikr during stretches"),
                    isOn: coordinator.binding(\.prayer.showDhikrInStretchOverlay)
                )
                .font(SukunType.body)

                Text(loc.t("onboarding.privacyBody", fallback: "Prayer times are fetched only from the provider you choose, cached for the day, and never sent anywhere else."))
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(loc.t("onboarding.enablePrayerSub", fallback: "You can enable Prayer First, switch providers, and pick your city at any time in Settings."))
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Step 3: Calendar & Permissions

    private var calendarStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            SukunCard {
                SukunEyebrow(text: "APPLE CALENDAR (ICLOUD, GOOGLE & EXCHANGE)")
                Text("Sukun reads busy meetings locally via macOS EventKit — no cloud login or OAuth setup required.")
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack {
                    if coordinator.integrations.isAppleCalendarAuthorized(preferences: coordinator.preferences) {
                        Label(coordinator.integrations.appleCalendarStatusText, systemImage: "checkmark.circle.fill")
                            .font(SukunType.callout)
                            .foregroundStyle(.green)
                    } else if coordinator.integrations.appleCalendarNeedsSystemSettings {
                        VStack(alignment: .leading, spacing: 6) {
                            Label(coordinator.integrations.appleCalendarStatusText, systemImage: "exclamationmark.triangle.fill")
                                .font(SukunType.caption)
                                .foregroundStyle(.orange)
                            Button {
                                coordinator.integrations.openCalendarPrivacySettings()
                            } label: {
                                Label("Open Privacy Settings…", systemImage: "gearshape")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.orange)
                        }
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
                        .disabled(isRequestingCalendar)
                    }
                }
            }

            SukunCard {
                Toggle(loc.t("general.launchAtLogin", fallback: "Launch at login"), isOn: Binding(
                    get: { coordinator.launchAtLoginEnabled },
                    set: { coordinator.setLaunchAtLogin($0) }
                ))
                .font(SukunType.body)
            }
        }
    }

    private func completeOnboarding() {
        coordinator.updatePreferences { $0.hasCompletedOnboarding = true }
        onFinish()
    }
}
