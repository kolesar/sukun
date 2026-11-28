import SukunCore
import SwiftUI

struct SmartAudioTabView: View {
    @Bindable var coordinator: AppCoordinator
    @State private var showLearnedDetails = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            gentleDeliverySection
            soundCuesSection
            bigScreenGuidanceSection
            adaptiveIntelligenceSection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var gentleDeliverySection: some View {
        GroupBox("Gentle Break Delivery") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Soft floating HUD before full screen", isOn: coordinator.binding(\.nudgeBeforeFullScreen))
                    .font(.system(size: 12))

                if coordinator.preferences.nudgeBeforeFullScreen {
                    Toggle("Auto-escalate HUD to full screen", isOn: coordinator.binding(\.autoEscalateToFullScreen))
                        .font(.system(size: 12))

                    if coordinator.preferences.autoEscalateToFullScreen {
                        HStack {
                            Text("Escalate after")
                                .font(.system(size: 12))
                            Spacer()
                            Stepper(
                                "\(coordinator.preferences.nudgeAutoEscalateSeconds)s",
                                value: coordinator.binding(\.nudgeAutoEscalateSeconds),
                                in: 10...90,
                                step: 5
                            )
                            .font(.system(size: 12, design: .monospaced))
                        }
                    }
                }

                HStack {
                    Text("Wait for typing pause")
                        .font(.system(size: 12))
                    Spacer()
                    Stepper(
                        "\(coordinator.preferences.waitForInputLullSeconds)s",
                        value: coordinator.binding(\.waitForInputLullSeconds),
                        in: 0...15,
                        step: 1
                    )
                    .font(.system(size: 12, design: .monospaced))
                }

                HStack {
                    Text("Test corner notification card")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Preview Stretch Card") {
                        coordinator.previewBreakNudge()
                    }
                    .font(.system(size: 11))
                    .buttonStyle(.bordered)
                    Button("Preview 20-20-20") {
                        coordinator.triggerEyeResetNow()
                    }
                    .font(.system(size: 11))
                    .buttonStyle(.bordered)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var soundCuesSection: some View {
        GroupBox("Sound Cues") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Play gentle break chimes", isOn: coordinator.binding(\.soundEnabled))
                    .font(.system(size: 12))

                if coordinator.preferences.soundEnabled {
                    HStack {
                        Text("Theme")
                            .font(.system(size: 12))
                        Spacer()
                        Picker("", selection: coordinator.binding(\.soundTheme)) {
                            ForEach(SoundTheme.allCases, id: \.self) { theme in
                                Text(theme.displayName).tag(theme)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 140)
                    }

                    HStack {
                        Text("Volume")
                            .font(.system(size: 12))
                        Slider(value: coordinator.binding(\.soundVolume), in: 0.1...1.0)
                        Button("Test") {
                            coordinator.playTestChime()
                        }
                        .font(.system(size: 11))
                        .buttonStyle(.bordered)
                    }

                    Toggle("Mute sounds during calls & Focus", isOn: coordinator.binding(\.muteSoundsInCallsOrFocus))
                        .font(.system(size: 12))
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var bigScreenGuidanceSection: some View {
        GroupBox("Big-Screen Guidance & Breathing") {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Breathing pacer")
                        .font(.system(size: 12))
                    Spacer()
                    Picker("", selection: coordinator.binding(\.breathCadence)) {
                        ForEach(BreathCadence.allCases, id: \.self) { cadence in
                            Text(cadence.displayName).tag(cadence)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 195)
                }

                Toggle("Eyes-free voice cues (speak stretch steps)", isOn: coordinator.binding(\.voiceCoachEnabled))
                    .font(.system(size: 12))

                Toggle("Calm timer mode (hide ticking seconds)", isOn: coordinator.binding(\.calmTimerMode))
                    .font(.system(size: 12))
            }
            .padding(.vertical, 4)
        }
    }

    private var adaptiveIntelligenceSection: some View {
        GroupBox("Adaptive & On-Device Intelligence") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Use Apple Intelligence Break Coach", isOn: coordinator.binding(\.useOnDeviceCoach))
                    .font(.system(size: 12))

                Toggle("Proactive stretches before long meeting blocks", isOn: coordinator.binding(\.proactivePreMeetingBreaks))
                    .font(.system(size: 12))

                Toggle("Learn from completions, snoozes & swaps", isOn: coordinator.binding(\.adaptToBehavior))
                    .font(.system(size: 12))

                Toggle("Target stretches to active work app", isOn: coordinator.binding(\.useFrontmostAppContext))
                    .font(.system(size: 12))

                Text("Status: \(coordinator.coachAvailability.label)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                if coordinator.preferences.useFrontmostAppContext {
                    let appLabel = coordinator.currentWorkContext.appName.map {
                        "\($0) (\(coordinator.currentWorkContext.category.displayName))"
                    } ?? coordinator.currentWorkContext.category.displayName
                    Text("Detected mode: \(appLabel)")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                TextField(
                    "Optional focus note (e.g. stiff neck, wrists)",
                    text: coordinator.binding(\.userErgonomicNote)
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))

                HStack {
                    Text(coordinator.adaptationInsight ?? "No learned adjustments yet")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Reset Learned") {
                        coordinator.resetLearnedHabits()
                    }
                    .font(.system(size: 10))
                    .buttonStyle(.bordered)
                }

                DisclosureGroup("View Learned Details", isExpanded: $showLearnedDetails) {
                    LearnedDetailsPanel(profile: coordinator.learnedProfile)
                        .padding(.top, 6)
                }
                .font(.system(size: 11, weight: .medium))
            }
            .padding(.vertical, 4)
        }
    }
}

private struct LearnedDetailsPanel: View {
    let profile: AdaptationProfile

    var body: some View {
        let workBreakdown = profile.workBreakdownToday()
        let favoredRegions = profile.topPreferredRegions(limit: 3)
        let favoredExercises = profile.favoredExerciseNames(limit: 3)
        let avoidedExercises = profile.avoidedExerciseNames()
        let contextualInsights = profile.contextualInsights(limit: 4)
        let hourlyEntries = profile.hourlyPacingAdjustments()

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                LearnedCountBadge(label: "Done", count: profile.totalCompletions, tint: .green)
                LearnedCountBadge(label: "Snoozed", count: profile.totalSnoozes, tint: .orange)
                LearnedCountBadge(label: "Skipped", count: profile.totalSkips, tint: .secondary)
                LearnedCountBadge(label: "Swapped", count: profile.totalSwaps, tint: .blue)
            }

            if !workBreakdown.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Today's Work Modes")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    ForEach(workBreakdown, id: \.category) { item in
                        HStack {
                            Text(item.category.displayName)
                                .font(.system(size: 10.5))
                            Spacer()
                            Text(SettingsFormatters.shortDuration(item.seconds))
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if !contextualInsights.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Contextual Bandit (Time × Mode × Load)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    ForEach(contextualInsights) { insight in
                        VStack(alignment: .leading, spacing: 1) {
                            HStack {
                                Text(insight.contextLabel)
                                    .font(.system(size: 10.5, weight: .medium))
                                Spacer()
                                Text("\(Int((insight.acceptanceRate * 100).rounded()))% · \(String(format: "%.2fx", insight.pacingMultiplier)) (\(insight.samples))")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(insight.pacingMultiplier > 1.01 ? .orange : .secondary)
                            }
                            if !insight.topRegions.isEmpty {
                                Text("Favors \(insight.topRegions.map(\.displayName).joined(separator: ", "))")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
            }

            if !favoredRegions.isEmpty || !favoredExercises.isEmpty || !avoidedExercises.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Body & Exercise Affinity")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    if !favoredRegions.isEmpty {
                        Text("Favored areas: \(favoredRegions.map(\.displayName).joined(separator: ", "))")
                            .font(.system(size: 10.5))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !favoredExercises.isEmpty {
                        Text("Liked stretches: \(favoredExercises.joined(separator: ", "))")
                            .font(.system(size: 10.5))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !avoidedExercises.isEmpty {
                        Text("De-prioritized: \(avoidedExercises.joined(separator: ", "))")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if !hourlyEntries.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Hourly Rhythm (activates at 3+ samples)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    ForEach(hourlyEntries, id: \.hour) { entry in
                        HStack {
                            Text(String(format: "%02d:00", entry.hour))
                                .font(.system(size: 10.5, design: .monospaced))
                            Spacer()
                            Text("\(Int((entry.acceptance * 100).rounded()))% accepted · \(String(format: "%.2fx", entry.multiplier)) (\(entry.samples))")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(entry.multiplier > 1.01 ? .orange : .secondary)
                        }
                    }
                }
            } else {
                Text("Complete, snooze, or swap a few breaks to build your personal model.")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary.opacity(0.4)))
    }
}
