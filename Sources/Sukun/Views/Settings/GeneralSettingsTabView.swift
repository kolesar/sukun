import SukunCore
import SwiftUI

struct GeneralSettingsTabView: View {
    @Bindable var coordinator: AppCoordinator
    var onReplayOnboarding: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GroupBox("Break Rhythm") {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Enable ergonomic stretch reminders", isOn: coordinator.binding(\.isEnabled))
                        .font(.system(size: 12.5, weight: .medium))

                    Divider()

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Stretch interval")
                                .font(.system(size: 12.5))
                            Text("Interrupts prolonged sitting before vascular & musculoskeletal stiffness builds.")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Stepper(
                            "\(coordinator.preferences.microBreakIntervalMinutes) min",
                            value: coordinator.binding(\.microBreakIntervalMinutes),
                            in: 10...120,
                            step: 5
                        )
                        .font(.system(size: 12, design: .monospaced))
                    }

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Minimum stretch hold")
                                .font(.system(size: 12.5))
                            Text("Baseline duration before a stretch session marks complete.")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Stepper(
                            "\(coordinator.preferences.minHoldSeconds)s",
                            value: coordinator.binding(\.minHoldSeconds),
                            in: 15...120,
                            step: 5
                        )
                        .font(.system(size: 12, design: .monospaced))
                    }

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Continuous sitting cap")
                                .font(.system(size: 12.5))
                            Text("Promotes a light 3–5 minute circulation walk once reached.")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Stepper(
                            "\(coordinator.preferences.maxContinuousSittingMinutes) min",
                            value: coordinator.binding(\.maxContinuousSittingMinutes),
                            in: 45...180,
                            step: 15
                        )
                        .font(.system(size: 12, design: .monospaced))
                    }

                    Toggle("20-20-20 Eye Resets (every 20 minutes)", isOn: coordinator.binding(\.eyeResetEnabled))
                        .font(.system(size: 12.5))
                }
                .padding(.vertical, 4)
            }

            GroupBox("Work Schedule") {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Weekdays only (Monday – Friday)", isOn: coordinator.binding(\.weekdaysOnly))
                        .font(.system(size: 12.5))

                    HStack {
                        Text("Active work hours")
                            .font(.system(size: 12.5))
                        Spacer()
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
                        .frame(width: 80)

                        Text("–").foregroundStyle(.secondary)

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
                        .frame(width: 80)
                    }

                    Text("Sukun automatically waits until your first keyboard or mouse activity before starting the workday clock.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 4)
            }

            GroupBox("System") {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Launch Sukun at Login", isOn: Binding(
                        get: { coordinator.launchAtLoginEnabled },
                        set: { val in coordinator.setLaunchAtLogin(val) }
                    ))
                    .font(.system(size: 12.5))

                    if let onReplayOnboarding {
                        HStack {
                            Text("Need a quick setup refresher?")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Run Setup Guide…") {
                                onReplayOnboarding()
                            }
                            .font(.system(size: 11.5))
                            .buttonStyle(.bordered)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
