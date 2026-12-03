import SukunCore
import SwiftUI

struct SmartAudioTabView: View {
    @Bindable var coordinator: AppCoordinator
    @State private var showLearnedDetails = false

    private var loc: LocalizationController { coordinator.localization }

    var body: some View {
        VStack(alignment: .leading, spacing: SukunSpace.lg) {
            gentleDeliverySection
            soundCuesSection
            bigScreenGuidanceSection
            adaptiveIntelligenceSection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var gentleDeliverySection: some View {
        SukunCard {
            SukunEyebrow(text: loc.t("general.flow", fallback: "FLOW PROTECTION"))

            Toggle(loc.t("general.softHud", fallback: "Soft HUD before full screen"), isOn: coordinator.binding(\.nudgeBeforeFullScreen))
                .font(SukunType.body)

            if coordinator.preferences.nudgeBeforeFullScreen {
                Toggle(loc.t("general.takeover", fallback: "Auto-escalate HUD to full screen"), isOn: coordinator.binding(\.autoEscalateToFullScreen))
                    .font(SukunType.body)

                if coordinator.preferences.autoEscalateToFullScreen {
                    HStack {
                        Text(loc.t("general.escalateAfter", fallback: "Escalate after"))
                            .font(SukunType.body)
                        Spacer()
                        Stepper(
                            "\(coordinator.preferences.nudgeAutoEscalateSeconds)s",
                            value: coordinator.binding(\.nudgeAutoEscalateSeconds),
                            in: 10...90,
                            step: 5
                        )
                        .font(.system(size: 12.5, design: .monospaced))
                    }
                }
            }

            HStack {
                Text("Wait for typing pause")
                    .font(SukunType.body)
                Spacer()
                Stepper(
                    "\(coordinator.preferences.waitForInputLullSeconds)s",
                    value: coordinator.binding(\.waitForInputLullSeconds),
                    in: 0...15,
                    step: 1
                )
                .font(.system(size: 12.5, design: .monospaced))
            }

            SukunDivider()

            VStack(alignment: .leading, spacing: SukunSpace.sm) {
                Text(loc.t("sound.livePreviews", fallback: "Live previews"))
                    .font(SukunType.captionMedium)
                    .foregroundStyle(.secondary)

                SukunFlowLayout(spacing: SukunSpace.sm, lineSpacing: SukunSpace.sm) {
                    Button(loc.t("sound.previewStretch", fallback: "Preview stretch HUD")) {
                        coordinator.previewBreakNudge()
                    }
                    .font(SukunType.captionMedium)
                    .buttonStyle(.bordered)

                    Button(loc.t("sound.previewEye", fallback: "Preview eye-reset HUD")) {
                        coordinator.triggerEyeResetNow()
                    }
                    .font(SukunType.captionMedium)
                    .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var soundCuesSection: some View {
        SukunCard {
            SukunEyebrow(text: loc.t("sound.chimes", fallback: "CHIMES"))

            Toggle(loc.t("sound.soundCues", fallback: "Sound cues"), isOn: coordinator.binding(\.soundEnabled))
                .font(SukunType.body)

            if coordinator.preferences.soundEnabled {
                SukunSettingRow(
                    title: loc.t("sound.theme", fallback: "Theme")
                ) {
                    Picker("", selection: coordinator.binding(\.soundTheme)) {
                        ForEach(SoundTheme.allCases, id: \.self) { theme in
                            Text(ContentText.soundTheme(theme)).tag(theme)
                        }
                    }
                    .labelsHidden()
                    .frame(minWidth: 170, maxWidth: 230)
                }

                HStack {
                    Text(loc.t("sound.volume", fallback: "Volume"))
                        .font(SukunType.body)
                    Slider(value: coordinator.binding(\.soundVolume), in: 0.1...1.0)
                    Button(loc.t("common.preview", fallback: "Preview")) {
                        coordinator.playTestChime()
                    }
                    .font(SukunType.captionMedium)
                    .buttonStyle(.bordered)
                }

                Toggle(loc.t("sound.quiet", fallback: "Quiet during calls and Focus"), isOn: coordinator.binding(\.muteSoundsInCallsOrFocus))
                    .font(SukunType.body)
            }
        }
    }

    private var bigScreenGuidanceSection: some View {
        SukunCard {
            SukunEyebrow(text: loc.t("sound.breathPacing", fallback: "BREATH PACING"))

            SukunSettingRow(
                title: loc.t("sound.cadence", fallback: "Cadence")
            ) {
                Picker("", selection: coordinator.binding(\.breathCadence)) {
                    ForEach(BreathCadence.allCases, id: \.self) { cadence in
                        Text(ContentText.breathCadence(cadence)).tag(cadence)
                    }
                }
                .labelsHidden()
                .frame(minWidth: 185, maxWidth: 245)
            }

            Toggle(loc.t("sound.spokenCues", fallback: "Spoken cues"), isOn: coordinator.binding(\.voiceCoachEnabled))
                .font(SukunType.body)

            Toggle(loc.t("sound.calmTimer", fallback: "Calm timer mode"), isOn: coordinator.binding(\.calmTimerMode))
                .font(SukunType.body)
        }
    }

    private var adaptiveIntelligenceSection: some View {
        SukunCard {
            SukunEyebrow(text: loc.t("sound.adaptiveEyebrow", fallback: "ADAPTIVE & ON-DEVICE INTELLIGENCE"))

            Toggle("Use AI Break Coach (Apple Intelligence / Local AI)", isOn: coordinator.binding(\.useOnDeviceCoach))
                .font(SukunType.body)

            if coordinator.preferences.useOnDeviceCoach {
                SukunSettingRow(
                    title: loc.t("coach.providerMode", fallback: "Coach engine")
                ) {
                    Picker("", selection: coordinator.binding(\.localAICoachMode)) {
                        ForEach(LocalAICoachMode.allCases, id: \.self) { mode in
                            Text(loc.t(mode.localizationKey, fallback: mode.displayName)).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .frame(minWidth: 210, maxWidth: 290)
                }

                if coordinator.preferences.localAICoachMode == .auto
                    || coordinator.preferences.localAICoachMode == .localOpenAIOnly {
                    VStack(alignment: .leading, spacing: SukunSpace.xs) {
                        HStack(spacing: SukunSpace.sm) {
                            TextField(
                                "\(loc.t("coach.endpointLabel", fallback: "Local endpoint URL")) (http://127.0.0.1:11434/v1)",
                                text: coordinator.binding(\.localAIEndpointURL)
                            )
                            .textFieldStyle(.roundedBorder)
                            .font(SukunType.callout)

                            Button {
                                Task { await coordinator.detectLocalAICoach() }
                            } label: {
                                if coordinator.isDetectingLocalAI {
                                    HStack(spacing: 5) {
                                        ProgressView().controlSize(.small)
                                        Text(loc.t("coach.detecting", fallback: "Detecting…"))
                                    }
                                } else {
                                    Text(loc.t("coach.detectLocal", fallback: "Detect local AI"))
                                }
                            }
                            .font(SukunType.captionMedium)
                            .buttonStyle(.bordered)
                            .disabled(coordinator.isDetectingLocalAI)
                        }

                        TextField(
                            loc.t("coach.modelLabel", fallback: "Preferred model (optional)"),
                            text: coordinator.binding(\.localAIModelName)
                        )
                        .textFieldStyle(.roundedBorder)
                        .font(SukunType.callout)
                    }
                }
            }

            HStack(spacing: 6) {
                SukunStatusDot(
                    color: coordinator.coachAvailability.isAIReady ? .green : .secondary,
                    size: 7,
                    pulse: false
                )
                Text(coordinator.coachAvailability.label)
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SukunDivider()

            Toggle(loc.t("calendars.preMeeting", fallback: "Pre-meeting breaks"), isOn: coordinator.binding(\.proactivePreMeetingBreaks))
                .font(SukunType.body)

            Toggle(loc.t("sound.adaptTo", fallback: "Adapt to my behavior"), isOn: coordinator.binding(\.adaptToBehavior))
                .font(SukunType.body)

            Toggle("Target stretches to active work app", isOn: coordinator.binding(\.useFrontmostAppContext))
                .font(SukunType.body)

            if coordinator.preferences.useFrontmostAppContext {
                let appLabel = coordinator.currentWorkContext.appName.map {
                    "\($0) (\(ContentText.workCategory(coordinator.currentWorkContext.category)))"
                } ?? ContentText.workCategory(coordinator.currentWorkContext.category)
                Text("Detected mode: \(appLabel)")
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
            }

            TextField(
                loc.t("general.coachNote", fallback: "Optional focus note (e.g. stiff neck, wrists)"),
                text: coordinator.binding(\.userErgonomicNote)
            )
            .textFieldStyle(.roundedBorder)
            .font(SukunType.callout)

            HStack {
                Text(coordinator.adaptationInsight ?? loc.t("sound.adaptEmpty", fallback: "No learned adjustments yet"))
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Reset Learned") {
                    coordinator.resetLearnedHabits()
                }
                .font(SukunType.captionMedium)
                .buttonStyle(.bordered)
            }

            DisclosureGroup("View Learned Details", isExpanded: $showLearnedDetails) {
                LearnedDetailsPanel(profile: coordinator.learnedProfile)
                    .padding(.top, 6)
            }
            .font(SukunType.callout)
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

        VStack(alignment: .leading, spacing: 10) {
            SukunFlowLayout(spacing: 6, lineSpacing: 6) {
                LearnedCountBadge(label: "Done", count: profile.totalCompletions, tint: .green)
                LearnedCountBadge(label: "Snoozed", count: profile.totalSnoozes, tint: .orange)
                LearnedCountBadge(label: "Skipped", count: profile.totalSkips, tint: .secondary)
                LearnedCountBadge(label: "Swapped", count: profile.totalSwaps, tint: .blue)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !workBreakdown.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Today's Work Modes")
                        .font(SukunType.captionMedium)
                        .foregroundStyle(.secondary)
                    ForEach(workBreakdown, id: \.category) { item in
                        HStack {
                            Text(ContentText.workCategory(item.category))
                                .font(SukunType.caption)
                            Spacer()
                            Text(SettingsFormatters.shortDuration(item.seconds))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if !contextualInsights.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Contextual Bandit (Time × Mode × Load)")
                        .font(SukunType.captionMedium)
                        .foregroundStyle(.secondary)
                    ForEach(contextualInsights) { insight in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(insight.contextLabel)
                                    .font(SukunType.captionMedium)
                                Spacer()
                                Text("\(Int((insight.acceptanceRate * 100).rounded()))% · \(String(format: "%.2fx", insight.pacingMultiplier)) (\(insight.samples))")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(insight.pacingMultiplier > 1.01 ? .orange : .secondary)
                            }
                            if !insight.topRegions.isEmpty {
                                Text("Favors \(insight.topRegions.map { ContentText.bodyRegion($0) }.joined(separator: ", "))")
                                    .font(SukunType.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            if !favoredRegions.isEmpty || !favoredExercises.isEmpty || !avoidedExercises.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Body & Exercise Affinity")
                        .font(SukunType.captionMedium)
                        .foregroundStyle(.secondary)
                    if !favoredRegions.isEmpty {
                        Text("Favored areas: \(favoredRegions.map { ContentText.bodyRegion($0) }.joined(separator: ", "))")
                            .font(SukunType.caption)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !favoredExercises.isEmpty {
                        Text("Liked stretches: \(favoredExercises.joined(separator: ", "))")
                            .font(SukunType.caption)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !avoidedExercises.isEmpty {
                        Text("De-prioritized: \(avoidedExercises.joined(separator: ", "))")
                            .font(SukunType.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if !hourlyEntries.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Hourly Rhythm (activates at 3+ samples)")
                        .font(SukunType.captionMedium)
                        .foregroundStyle(.secondary)
                    ForEach(hourlyEntries, id: \.hour) { entry in
                        HStack {
                            Text(String(format: "%02d:00", entry.hour))
                                .font(.system(size: 12, design: .monospaced))
                            Spacer()
                            Text("\(Int((entry.acceptance * 100).rounded()))% · \(String(format: "%.2fx", entry.multiplier)) (\(entry.samples))")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(entry.multiplier > 1.01 ? .orange : .secondary)
                        }
                    }
                }
            } else {
                Text("Complete, snooze, or swap a few breaks to build your personal model.")
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: SukunRadius.control).fill(.quaternary.opacity(0.4)))
    }
}
