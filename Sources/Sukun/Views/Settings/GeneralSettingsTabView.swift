import SukunCore
import SwiftUI

struct GeneralSettingsTabView: View {
    @Bindable var coordinator: AppCoordinator
    var onReplayOnboarding: (() -> Void)? = nil

    @State private var showResetTodayConfirm = false
    @State private var showDeleteHistoryConfirm = false

    private var loc: LocalizationController { coordinator.localization }

    var body: some View {
        VStack(alignment: .leading, spacing: SukunSpace.lg) {
            languageAndAppearanceCard
            breakRhythmCard
            workScheduleCard
            systemAndDataCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .alert(
            loc.t("general.resetConfirmTitle", fallback: "Reset today"),
            isPresented: $showResetTodayConfirm
        ) {
            Button(loc.t("common.cancel", fallback: "Cancel"), role: .cancel) {}
            Button(loc.t("general.resetToday", fallback: "Reset today"), role: .destructive) {
                coordinator.resetTodayStats()
            }
        } message: {
            Text(loc.t("general.resetConfirmBody", fallback: "Reset today's counters? Your history for previous days is kept."))
        }
        .alert(
            loc.t("general.deleteConfirmTitle", fallback: "Delete all history"),
            isPresented: $showDeleteHistoryConfirm
        ) {
            Button(loc.t("common.cancel", fallback: "Cancel"), role: .cancel) {}
            Button(loc.t("general.deleteHistory", fallback: "Delete all history"), role: .destructive) {
                coordinator.deleteAllHistory()
            }
        } message: {
            Text(loc.t("general.deleteConfirmBody", fallback: "Delete all stored history, learned preferences, and counts? This cannot be undone."))
        }
    }

    // MARK: - Language & Appearance

    private var languageAndAppearanceCard: some View {
        SukunCard {
            SukunEyebrow(text: "\(loc.t("general.language", fallback: "LANGUAGE")) · \(loc.t("general.theme", fallback: "APPEARANCE"))")

            SukunSettingRow(
                title: loc.t("general.language", fallback: "Language"),
                subtitle: loc.t("onboarding.languageHint", fallback: "Choose the language for the interface. Applies immediately.")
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
                .frame(minWidth: 190, maxWidth: 230)
            }

            SukunDivider()

            SukunSettingRow(
                title: loc.t("general.theme", fallback: "Appearance"),
                subtitle: loc.t("general.themeSub", fallback: "Follows macOS Light or Dark appearance automatically unless overridden.")
            ) {
                SukunSegmentedControl(
                    options: Array(AppTheme.allCases),
                    selection: coordinator.binding(\.appTheme),
                    accessibilityLabel: loc.t("general.theme", fallback: "Appearance")
                ) { theme in
                    loc.t(theme.localizationKey, fallback: theme.displayName)
                }
            }

            SukunDivider()

            SukunSettingRow(
                title: loc.t("general.shortcut", fallback: "Global shortcut"),
                subtitle: loc.t("general.globalShortcutSub", fallback: "Start a calm stretch break or dismiss an active overlay from any app.")
            ) {
                HStack(spacing: SukunSpace.sm) {
                    SukunKeyCap(label: "⌃⌥B")
                    Toggle("", isOn: coordinator.binding(\.globalShortcutEnabled))
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            }
        }
    }

    // MARK: - Break Rhythm

    private var breakRhythmCard: some View {
        SukunCard {
            SukunEyebrow(text: loc.t("general.pacing", fallback: "PACING"))

            SukunSettingRow(
                title: loc.t("general.gentle", fallback: "Gentle reminders"),
                subtitle: loc.t("general.gentleSub", fallback: "Turn every nudge off without losing your learned rhythm.")
            ) {
                Toggle("", isOn: coordinator.binding(\.isEnabled))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }

            SukunDivider()

            SukunSettingRow(
                title: loc.t("general.interval", fallback: "Micro-break interval"),
                subtitle: loc.t("general.intervalSub", fallback: "Evidence default: 30 minutes of active sitting.")
            ) {
                Stepper(
                    loc.f("general.minutesValue", coordinator.preferences.microBreakIntervalMinutes, fallback: "\(coordinator.preferences.microBreakIntervalMinutes) min"),
                    value: coordinator.binding(\.microBreakIntervalMinutes),
                    in: 10...120,
                    step: 5
                )
                .font(.system(size: 12.5, design: .monospaced))
            }

            SukunSettingRow(
                title: loc.t("general.minHold", fallback: "Minimum stretch hold"),
                subtitle: loc.t("general.minHoldSub", fallback: "Baseline duration before a stretch session marks complete.")
            ) {
                Stepper(
                    loc.f("general.secondsValue", coordinator.preferences.minHoldSeconds, fallback: "\(coordinator.preferences.minHoldSeconds) s"),
                    value: coordinator.binding(\.minHoldSeconds),
                    in: 15...120,
                    step: 5
                )
                .font(.system(size: 12.5, design: .monospaced))
            }

            SukunSettingRow(
                title: loc.t("general.sittingCap", fallback: "Hard sitting cap"),
                subtitle: loc.t("general.sittingCapSub", fallback: "A walking break is recommended when the cap is reached.")
            ) {
                Stepper(
                    loc.f("general.minutesValue", coordinator.preferences.maxContinuousSittingMinutes, fallback: "\(coordinator.preferences.maxContinuousSittingMinutes) min"),
                    value: coordinator.binding(\.maxContinuousSittingMinutes),
                    in: 45...180,
                    step: 15
                )
                .font(.system(size: 12.5, design: .monospaced))
            }

            SukunDivider()

            SukunSettingRow(
                title: loc.t("general.eyeResets", fallback: "20-20-20 eye resets"),
                subtitle: loc.t("general.eyeResetsSub", fallback: "Every 20 minutes, look 20 feet away for 20 seconds.")
            ) {
                Toggle("", isOn: coordinator.binding(\.eyeResetEnabled))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
        }
    }

    // MARK: - Work Schedule

    private var workScheduleCard: some View {
        SukunCard {
            SukunEyebrow(text: loc.t("general.workWindow", fallback: "WORK WINDOW"))

            SukunSettingRow(
                title: loc.t("general.weekdays", fallback: "Weekdays only"),
                subtitle: loc.t("general.weekdaysSub", fallback: "Weekends stay quiet and unjudged.")
            ) {
                Toggle("", isOn: coordinator.binding(\.weekdaysOnly))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }

            SukunDivider()

            SukunSettingRow(
                title: loc.t("general.workWindow", fallback: "Work window")
            ) {
                HStack(spacing: SukunSpace.xs) {
                    Picker("", selection: Binding(
                        get: { coordinator.preferences.startHour },
                        set: { val in
                            coordinator.updatePreferences { prefs in
                                prefs.startHour = val
                                if prefs.endHour <= val {
                                    prefs.endHour = min(23, val + 1)
                                }
                            }
                        }
                    )) {
                        ForEach(5..<22, id: \.self) { h in
                            Text(String(format: "%02d:00", h)).tag(h)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 84)

                    Text(loc.t("general.to", fallback: "to"))
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)

                    Picker("", selection: Binding(
                        get: { coordinator.preferences.endHour },
                        set: { val in
                            coordinator.updatePreferences { prefs in
                                prefs.endHour = val
                                if prefs.startHour >= val {
                                    prefs.startHour = max(5, val - 1)
                                }
                            }
                        }
                    )) {
                        ForEach(6..<24, id: \.self) { h in
                            Text(String(format: "%02d:00", h)).tag(h)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 84)
                }
            }

            Text(loc.t("general.workWindowAutoNote", fallback: "Sukun automatically waits until your first keyboard or mouse activity before starting the workday clock."))
                .font(SukunType.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - System & Your Data

    private var systemAndDataCard: some View {
        SukunCard {
            SukunEyebrow(text: loc.t("general.data", fallback: "SYSTEM & YOUR DATA"))

            SukunSettingRow(
                title: loc.t("general.launchAtLogin", fallback: "Launch at login"),
                subtitle: loc.t("general.launchAtLoginSub", fallback: "Start quietly in the menu bar.")
            ) {
                Toggle("", isOn: Binding(
                    get: { coordinator.launchAtLoginEnabled },
                    set: { val in coordinator.setLaunchAtLogin(val) }
                ))
                .toggleStyle(.switch)
                .labelsHidden()
            }

            SukunDivider()

            SukunFlowLayout(spacing: SukunSpace.sm, lineSpacing: SukunSpace.sm) {
                if let onReplayOnboarding {
                    Button(loc.t("general.replay", fallback: "Replay the welcome tour")) {
                        onReplayOnboarding()
                    }
                    .font(SukunType.captionMedium)
                    .buttonStyle(.bordered)
                }

                Button(loc.t("general.resetToday", fallback: "Reset today")) {
                    showResetTodayConfirm = true
                }
                .font(SukunType.captionMedium)
                .buttonStyle(.bordered)

                Button(loc.t("general.deleteHistory", fallback: "Delete all history"), role: .destructive) {
                    showDeleteHistoryConfirm = true
                }
                .font(SukunType.captionMedium)
                .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
