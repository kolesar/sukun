import Observation
import SukunCore
import SwiftUI

@Observable
@MainActor
final class OverlaySessionState {
    var isPaused: Bool = false
    var sessionMuted: Bool = false
    var breathCadence: BreathCadence
    var voiceCoachEnabled: Bool
    var calmTimerMode: Bool
    var showDhikr: Bool
    var dhikrLanguage: DhikrLanguage
    var appLanguageCode: String
    var currentDhikr: DhikrItem

    init(
        breathCadence: BreathCadence = .resonance446,
        voiceCoachEnabled: Bool = false,
        calmTimerMode: Bool = false,
        sessionMuted: Bool = false,
        showDhikr: Bool = false,
        dhikrLanguage: DhikrLanguage = .followApp,
        appLanguageCode: String = Loc.currentCode,
        currentDhikr: DhikrItem = DhikrLibrary.items[0]
    ) {
        self.breathCadence = breathCadence
        self.voiceCoachEnabled = voiceCoachEnabled
        self.calmTimerMode = calmTimerMode
        self.sessionMuted = sessionMuted
        self.showDhikr = showDhikr
        self.dhikrLanguage = dhikrLanguage
        self.appLanguageCode = appLanguageCode
        self.currentDhikr = currentDhikr
    }
}

/// Calm, low-cognitive-load restorative break overlay built around 3 quiet focal points:
/// (1) Breath-synced posture silhouette, (2) single distance-readable step cue,
/// and (3) one optional contemplative slot (breath-synced Dhikr or brief safety cue).
struct OverlayView: View {
    let recommendation: BreakRecommendation
    let minHoldSeconds: Int
    let animateEntrance: Bool
    @Bindable var session: OverlaySessionState
    let onComplete: () -> Void
    let onSkip: () -> Void
    let onSnooze: (Int) -> Void
    let onNext: () -> Void
    var onPhaseCue: ((ExercisePhase, Bool) -> Void)? = nil
    var onCompletionReadyCue: (() -> Void)? = nil
    var onPauseChanged: ((Bool) -> Void)? = nil
    var onToggleBreathCadence: ((BreathCadence) -> Void)? = nil
    var onToggleVoiceCoach: ((Bool) -> Void)? = nil
    var onToggleCalmTimer: ((Bool) -> Void)? = nil
    var onToggleDhikr: ((Bool) -> Void)? = nil
    var onNextDhikr: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    @State private var elapsedSeconds: Int = 0
    @State private var canDismiss = false
    @State private var showContent: Bool
    @State private var lastAnnouncedPhaseIndex: Int = -1
    @State private var countdownTask: Task<Void, Never>?

    @State private var breathElapsed: TimeInterval = 0
    @State private var lastBreathTick: Date?
    @State private var lastPointerMoveDate: Date = Date()
    @State private var isHoveringChrome: Bool = false
    @State private var isHoveringDhikr: Bool = false

    private var exercise: Exercise { recommendation.exercise }
    private var totalDuration: Int {
        max(exercise.durationSeconds, exercise.breakKind == .eyeReset2020 ? 20 : minHoldSeconds)
    }
    private var phases: [ExercisePhase] {
        exercise.resolvedPhases(forTotalSeconds: totalDuration)
    }

    init(
        recommendation: BreakRecommendation,
        minHoldSeconds: Int,
        animateEntrance: Bool = true,
        session: OverlaySessionState = OverlaySessionState(),
        onComplete: @escaping () -> Void,
        onSkip: @escaping () -> Void,
        onSnooze: @escaping (Int) -> Void,
        onNext: @escaping () -> Void,
        onPhaseCue: ((ExercisePhase, Bool) -> Void)? = nil,
        onCompletionReadyCue: (() -> Void)? = nil,
        onPauseChanged: ((Bool) -> Void)? = nil,
        onToggleBreathCadence: ((BreathCadence) -> Void)? = nil,
        onToggleVoiceCoach: ((Bool) -> Void)? = nil,
        onToggleCalmTimer: ((Bool) -> Void)? = nil,
        onToggleDhikr: ((Bool) -> Void)? = nil,
        onNextDhikr: (() -> Void)? = nil
    ) {
        self.recommendation = recommendation
        self.minHoldSeconds = minHoldSeconds
        self.animateEntrance = animateEntrance
        self.session = session
        self.onComplete = onComplete
        self.onSkip = onSkip
        self.onSnooze = onSnooze
        self.onNext = onNext
        self.onPhaseCue = onPhaseCue
        self.onCompletionReadyCue = onCompletionReadyCue
        self.onPauseChanged = onPauseChanged
        self.onToggleBreathCadence = onToggleBreathCadence
        self.onToggleVoiceCoach = onToggleVoiceCoach
        self.onToggleCalmTimer = onToggleCalmTimer
        self.onToggleDhikr = onToggleDhikr
        self.onNextDhikr = onNextDhikr
        self._showContent = State(initialValue: !animateEntrance)
    }

    private var secondsRemaining: Int {
        max(0, totalDuration - elapsedSeconds)
    }

    private var progress: Double {
        guard totalDuration > 0 else { return 1.0 }
        return min(1.0, Double(elapsedSeconds) / Double(totalDuration))
    }

    private struct PhaseSnapshot {
        let index: Int
        let phase: ExercisePhase
        let phaseElapsed: Int
        let phaseRemaining: Int
        let phaseProgress: Double
    }

    private var currentPhaseSnapshot: PhaseSnapshot {
        let list = phases
        guard !list.isEmpty else {
            let fallback = ExercisePhase(
                id: exercise.id,
                headline: ContentText.exerciseName(exercise).uppercased(),
                cue: ContentText.exerciseInstructions(exercise),
                durationSeconds: totalDuration
            )
            return PhaseSnapshot(index: 0, phase: fallback, phaseElapsed: elapsedSeconds, phaseRemaining: secondsRemaining, phaseProgress: progress)
        }
        var cursor = 0
        for (idx, phase) in list.enumerated() {
            let nextCursor = cursor + phase.durationSeconds
            if elapsedSeconds < nextCursor || idx == list.count - 1 {
                let inPhase = max(0, elapsedSeconds - cursor)
                let rem = max(0, nextCursor - elapsedSeconds)
                let prog = min(1.0, Double(inPhase) / Double(max(1, phase.durationSeconds)))
                return PhaseSnapshot(index: idx, phase: phase, phaseElapsed: inPhase, phaseRemaining: rem, phaseProgress: prog)
            }
            cursor = nextCursor
        }
        let last = list[list.count - 1]
        return PhaseSnapshot(index: list.count - 1, phase: last, phaseElapsed: last.durationSeconds, phaseRemaining: 0, phaseProgress: 1.0)
    }

    private func currentBreathTime(at date: Date) -> TimeInterval {
        if session.isPaused { return breathElapsed }
        if let lastBreathTick {
            return breathElapsed + min(0.1, max(0, date.timeIntervalSince(lastBreathTick)))
        }
        return breathElapsed
    }

    private func isChromeActive(at date: Date) -> Bool {
        if session.isPaused || canDismiss || isHoveringChrome {
            return true
        }
        return date.timeIntervalSince(lastPointerMoveDate) < 3.2
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: session.isPaused || reduceMotion)) { timeline in
            let bTime = currentBreathTime(at: timeline.date)
            let breathSample = session.breathCadence.sample(at: bTime)
            let effectiveOpenness = reduceMotion ? 0.55 : breathSample.openness
            let snap = currentPhaseSnapshot
            let chromeActive = reduceMotion ? true : isChromeActive(at: timeline.date)
            let auraHue: Double = session.showDhikr ? 0.50 : 0.08

            ZStack {
                Color(red: 0.04, green: 0.05, blue: 0.07)
                    .opacity(contrast == .increased ? 0.96 : 0.90)

                // Soft ambient radial aura locked 1:1 with the breathing cadence (static when Reduce Motion is enabled)
                RadialGradient(
                    colors: [
                        Color(hue: auraHue, saturation: 0.52, brightness: 0.34)
                            .opacity(0.22 + 0.24 * effectiveOpenness),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 90,
                    endRadius: 680
                )
                .scaleEffect(reduceMotion ? 1.0 : 0.92 + 0.24 * effectiveOpenness)

                VStack(spacing: 0) {
                    topControlBar
                        .padding(.horizontal, 28)
                        .padding(.top, 22)
                        .padding(.bottom, 6)
                        .opacity(chromeActive ? 1.0 : 0.22)
                        .animation(SukunMotion.gentle(reduceMotion: reduceMotion), value: chromeActive)

                    Spacer(minLength: 10)

                    // 3-focus calm center stage
                    VStack(spacing: 20) {
                        // Focus 1: Breath pacer + Hero synchronized posture visual
                        VStack(spacing: 14) {
                            breathHeader(sample: breathSample)
                            heroStage(breathSample: breathSample, effectiveOpenness: effectiveOpenness, phaseSnapshot: snap)
                        }

                        // Focus 2: Single distance-readable step command
                        stepCommandBanner(phaseSnapshot: snap)

                        // Focus 3: Single quiet contextual slot (breath-synced Dhikr OR brief cue)
                        if session.showDhikr {
                            dhikrSlot(breathSample: breathSample)
                        } else {
                            quietCoachingSlot
                        }
                    }
                    .padding(.horizontal, 36)
                    .frame(maxWidth: 680)

                    Spacer(minLength: 10)

                    bottomActionDock
                        .padding(.top, 8)
                        .padding(.bottom, 10)
                        .opacity(chromeActive ? 1.0 : 0.56)
                        .animation(SukunMotion.gentle(reduceMotion: reduceMotion), value: chromeActive)

                    shortcutLegend
                        .padding(.bottom, 20)
                        .opacity(chromeActive ? 0.72 : 0.0)
                        .animation(SukunMotion.gentle(reduceMotion: reduceMotion), value: chromeActive)
                }
                .opacity(showContent ? 1 : 0)
            }
            .onContinuousHover { phase in
                if case .active = phase {
                    lastPointerMoveDate = Date()
                }
            }
            .onChange(of: timeline.date) { _, newDate in
                if session.isPaused || reduceMotion {
                    lastBreathTick = nil
                } else if let prev = lastBreathTick {
                    breathElapsed += min(0.1, max(0, newDate.timeIntervalSince(prev)))
                    lastBreathTick = newDate
                } else {
                    lastBreathTick = newDate
                }
            }
        }
        .ignoresSafeArea()
        .onAppear {
            lastPointerMoveDate = Date()
            if animateEntrance && !reduceMotion {
                withAnimation(.easeOut(duration: 0.35)) {
                    showContent = true
                }
            } else {
                showContent = true
            }
            elapsedSeconds = 0
            canDismiss = false
            lastAnnouncedPhaseIndex = -1
            breathElapsed = 0
            lastBreathTick = Date()
            announcePhaseIfNeeded(index: 0, isInitial: true)
            startCountdown()
        }
        .onDisappear {
            countdownTask?.cancel()
            countdownTask = nil
        }
        .onChange(of: session.isPaused) { _, paused in
            lastBreathTick = paused ? nil : Date()
            if paused { lastPointerMoveDate = Date() }
            onPauseChanged?(paused)
        }
    }

    // MARK: - Minimal Top Chrome (Auto-Fading)

    private var topControlBar: some View {
        HStack(spacing: 12) {
            if recommendation.generatedByAI {
                Label(Loc.t("insights.coachEyebrow", fallback: "On-Device Coach"), systemImage: "sparkles")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.84))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .glassEffect(.regular, in: .capsule)
            } else {
                Label(ContentText.bodyRegion(exercise.bodyRegion), systemImage: exercise.bodyRegion.sfSymbol)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.84))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .glassEffect(.regular, in: .capsule)
            }

            Spacer()

            HStack(spacing: 8) {
                Menu {
                    Section(Loc.t("sound.breathPacing", fallback: "Breathing Pacer (B)")) {
                        ForEach(BreathCadence.allCases, id: \.self) { cadence in
                            Button {
                                session.breathCadence = cadence
                                onToggleBreathCadence?(cadence)
                            } label: {
                                if session.breathCadence == cadence {
                                    Label(ContentText.breathCadence(cadence), systemImage: "checkmark")
                                } else {
                                    Text(ContentText.breathCadence(cadence))
                                }
                            }
                        }
                    }

                    Section(Loc.t("nav.soundPacing", fallback: "Audio & Guidance")) {
                        Button {
                            session.voiceCoachEnabled.toggle()
                            onToggleVoiceCoach?(session.voiceCoachEnabled)
                            if session.voiceCoachEnabled {
                                onPhaseCue?(currentPhaseSnapshot.phase, true)
                            }
                        } label: {
                            Label(
                                session.voiceCoachEnabled ? "Voice Coach: On (V)" : "Voice Coach: Off (V)",
                                systemImage: session.voiceCoachEnabled ? "waveform.circle.fill" : "waveform.circle"
                            )
                        }

                        Button {
                            session.sessionMuted.toggle()
                        } label: {
                            Label(
                                session.sessionMuted ? "Unmute Audio (M)" : "Mute Audio (M)",
                                systemImage: session.sessionMuted ? "speaker.wave.2" : "speaker.slash"
                            )
                        }

                        Button {
                            session.calmTimerMode.toggle()
                            onToggleCalmTimer?(session.calmTimerMode)
                        } label: {
                            Label(
                                session.calmTimerMode ? "Show Countdown Timer (T)" : Loc.t("sound.calmTimer", fallback: "Calm Timer Mode (T)"),
                                systemImage: session.calmTimerMode ? "timer" : "leaf.fill"
                            )
                        }
                    }

                    Section(Loc.t("prayerPage.dhikrTitle", fallback: "Mindful Dhikr")) {
                        Button {
                            session.showDhikr.toggle()
                            onToggleDhikr?(session.showDhikr)
                        } label: {
                            Label(
                                session.showDhikr ? "Hide Dhikr (D)" : "Show Dhikr (D)",
                                systemImage: session.showDhikr ? "moon.stars.fill" : "moon.stars"
                            )
                        }

                        if session.showDhikr {
                            Button {
                                onNextDhikr?()
                            } label: {
                                Label("Next Dhikr (Z)", systemImage: "arrow.triangle.2.circlepath")
                            }
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.90))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Overlay Options (B · V · M · T · D)")

                Button(action: onSkip) {
                    HStack(spacing: 6) {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                        Text(Loc.t("common.close", fallback: "Close"))
                    }
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .glassEffect(.regular.interactive(), in: .capsule)
                }
                .buttonStyle(.plain)
                .help(Loc.t("tooltip.skipEsc", fallback: "Close Overlay (Esc)"))
            }
        }
        .onHover { hovering in
            isHoveringChrome = hovering
            if hovering { lastPointerMoveDate = Date() }
        }
    }

    // MARK: - Focus 1: Breath Header & Synchronized Hero Stage

    private func breathHeader(sample: BreathSample) -> some View {
        let stanceText = exercise.requiresStanding
            ? Loc.t("common.standing", fallback: "Standing").uppercased()
            : Loc.t("common.seated", fallback: "Seated").uppercased()

        return VStack(spacing: 6) {
            Text(session.isPaused
                 ? Loc.t("common.pause", fallback: "Paused").uppercased()
                 : ContentText.breathStage(sample.stage).uppercased())
                .font(.system(size: 13.5, weight: .medium, design: .rounded))
                .tracking(3.2)
                .foregroundStyle(session.isPaused ? .orange : .white.opacity(0.76))

            Text(ContentText.exerciseName(exercise))
                .font(.system(size: 36, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)

            Text(stanceText)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .tracking(2.0)
                .foregroundStyle(Color.orange.opacity(0.88))
        }
    }

    private func heroStage(breathSample: BreathSample, effectiveOpenness: Double, phaseSnapshot: PhaseSnapshot) -> some View {
        let haloScale = reduceMotion ? 1.0 : (0.88 + 0.16 * effectiveOpenness)
        let ringScale = reduceMotion ? 1.0 : (0.92 + 0.10 * effectiveOpenness)
        let shimmerOpacity = reduceMotion
            ? 0.34
            : (breathSample.stage == .hold
               ? 0.34 + 0.22 * sin(breathSample.stageProgress * .pi)
               : 0.20 + 0.24 * effectiveOpenness)
        let accentColor: Color = session.showDhikr ? .teal : .orange

        return ZStack {
            // Soft outer expanding breath halo
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            accentColor.opacity(0.18 * effectiveOpenness + 0.05),
                            accentColor.opacity(0.03),
                            .clear
                        ],
                        center: .center,
                        startRadius: 42,
                        endRadius: 146
                    )
                )
                .frame(width: 276, height: 276)
                .scaleEffect(haloScale)

            // Delicate breath boundary ring
            Circle()
                .stroke(
                    Color.white.opacity(shimmerOpacity),
                    style: StrokeStyle(lineWidth: 1.8, dash: breathSample.stage == .hold && !reduceMotion ? [4, 4] : [])
                )
                .frame(width: 222, height: 222)
                .scaleEffect(ringScale)

            // Subtle progress track
            Circle()
                .stroke(Color.white.opacity(contrast == .increased ? 0.22 : 0.10), lineWidth: 4.5)
                .frame(width: 236, height: 236)

            // Smooth overall break progress arc
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    AngularGradient(
                        colors: session.showDhikr ? [.teal, .mint, .teal] : [.orange, .yellow, .orange],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
                )
                .frame(width: 236, height: 236)
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .linear(duration: 0.95), value: progress)

            // Animated posture vector silhouette synced 1:1 with the breathing cadence
            ExerciseAnimationView(
                exerciseID: exercise.id,
                bodyRegion: exercise.bodyRegion,
                activeSide: phaseSnapshot.phase.side,
                isPaused: session.isPaused,
                breathOpenness: reduceMotion ? 0.55 : effectiveOpenness
            )
            .frame(width: 184, height: 184)
            .opacity(session.isPaused ? 0.42 : 1.0)

            if session.isPaused {
                Label(Loc.t("common.pause", fallback: "Paused"), systemImage: "pause.fill")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .glassEffect(.regular.tint(.orange.opacity(0.45)), in: .capsule)
            }
        }
        .frame(width: 276, height: 252)
    }

    // MARK: - Focus 2: Single Distance-Readable Step Command

    private func stepCommandBanner(phaseSnapshot: PhaseSnapshot) -> some View {
        let phase = phaseSnapshot.phase
        let stepCount = phases.count
        let phaseHeadline = ContentText.phaseHeadline(exerciseID: exercise.id, phase: phase)
        let phaseCue = ContentText.phaseCue(exerciseID: exercise.id, phase: phase)

        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                if stepCount > 1 {
                    Text(Loc.f("overlay.phase", phaseSnapshot.index + 1, stepCount, fallback: "Phase \(phaseSnapshot.index + 1) of \(stepCount)").uppercased())
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .tracking(1.6)
                        .foregroundStyle(.white.opacity(0.78))
                }

                if let sideLabel = ContentText.exerciseSide(phase.side) {
                    Text(sideLabel)
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(phase.side == .transition ? .yellow : .orange)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule()
                                .fill((phase.side == .transition ? Color.yellow : Color.orange).opacity(0.18))
                        )
                }

                if !session.calmTimerMode {
                    Text("·")
                        .foregroundStyle(.white.opacity(0.45))
                    Text(canDismiss
                         ? Loc.t("overlay.finishing", fallback: "Finishing · well done")
                         : "\(phaseSnapshot.phaseRemaining)s · \(secondsRemaining)s")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(canDismiss ? .green.opacity(0.95) : .white.opacity(0.74))
                }
            }

            Text(canDismiss ? Loc.t("overlay.finishing", fallback: "COMPLETE — ONE EASY BREATH") : phaseHeadline)
                .font(.system(size: 24, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .contentTransition(reduceMotion ? .identity : .numericText())
                .animation(SukunMotion.standard(reduceMotion: reduceMotion), value: phase.id)

            Text(phaseCue)
                .font(.system(size: 16.5, weight: .regular, design: .rounded))
                .foregroundStyle(.white.opacity(0.88))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 540)

            if stepCount > 1 {
                HStack(spacing: 6) {
                    ForEach(Array(phases.enumerated()), id: \.element.id) { idx, item in
                        let fillRatio: Double = {
                            if idx < phaseSnapshot.index { return 1.0 }
                            if idx > phaseSnapshot.index { return 0.0 }
                            return phaseSnapshot.phaseProgress
                        }()
                        GeometryReader { barGeo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.16))
                                Capsule()
                                    .fill(item.side == .transition ? Color.yellow.opacity(0.85) : Color.orange.opacity(0.9))
                                    .frame(width: barGeo.size.width * fillRatio)
                            }
                        }
                        .frame(width: min(56, max(20, 260 / CGFloat(stepCount))), height: 4)
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .frame(maxWidth: 620)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }

    // MARK: - Focus 3: Breath-Synced Dhikr OR Quiet Safety Cue

    private func dhikrSlot(breathSample: BreathSample) -> some View {
        let dhikr = session.currentDhikr
        let isExhaling = breathSample.stage == .exhale
        let activePrompt = isExhaling ? dhikr.exhalePrompt : dhikr.inhalePrompt

        let showTranslit = DhikrPresentation.showsTransliteration(
            preference: session.dhikrLanguage,
            appLanguageCode: session.appLanguageCode
        )
        let showMeaning = DhikrPresentation.showsMeaning(
            preference: session.dhikrLanguage,
            appLanguageCode: session.appLanguageCode
        )
        let showBreathGuidance = DhikrPresentation.showsBreathGuidance(
            preference: session.dhikrLanguage,
            appLanguageCode: session.appLanguageCode
        )
        let translation = showMeaning
            ? DhikrPresentation.meaning(
                for: dhikr,
                preference: session.dhikrLanguage,
                appLanguageCode: session.appLanguageCode
            )
            : nil

        return VStack(alignment: .center, spacing: 8) {
            Text(dhikr.arabic)
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .environment(\.layoutDirection, .rightToLeft)

            if showTranslit {
                Text(dhikr.transliteration)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .italic()
                    .foregroundStyle(.white.opacity(0.88))
                    .multilineTextAlignment(.center)
            }

            if let translation, !translation.isEmpty {
                Text(translation)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundStyle(.white.opacity(0.78))
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }

            if showBreathGuidance, let activePrompt, !activePrompt.isEmpty {
                HStack(spacing: 6) {
                    Circle()
                        .fill(isExhaling ? Color.mint : Color.teal)
                        .frame(width: 6, height: 6)
                    Text(isExhaling ? "Exhale: \(activePrompt)" : "Inhale: \(activePrompt)")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.teal.opacity(0.95))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.teal.opacity(0.16)))
                .animation(SukunMotion.standard(reduceMotion: reduceMotion), value: isExhaling)
            }

            HStack(spacing: 8) {
                if let idx = DhikrLibrary.items.firstIndex(where: { $0.id == dhikr.id }) {
                    Text("\(idx + 1)/\(DhikrLibrary.items.count)")
                        .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.teal.opacity(0.9))
                    Text("·")
                        .foregroundStyle(.white.opacity(0.38))
                }

                Text(dhikr.source)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(.white.opacity(isHoveringDhikr ? 0.78 : 0.56))

                Text("·")
                    .foregroundStyle(.white.opacity(0.38))

                Button {
                    onNextDhikr?()
                } label: {
                    Label("Next (Z)", systemImage: "arrow.triangle.2.circlepath")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(isHoveringDhikr ? 0.94 : 0.72))
                }
                .buttonStyle(.plain)
            }
            .animation(SukunMotion.standard(reduceMotion: reduceMotion), value: isHoveringDhikr)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .frame(maxWidth: 600)
        .glassEffect(.regular.tint(.teal.opacity(0.14)), in: .rect(cornerRadius: 18))
        .onHover { hovering in
            isHoveringDhikr = hovering
            if hovering { lastPointerMoveDate = Date() }
        }
    }

    private var quietCoachingSlot: some View {
        let localizedSafety = ContentText.exerciseSafety(exercise)
        let focusText = recommendation.generatedByAI ? recommendation.focusCue : localizedSafety

        return VStack(spacing: 4) {
            Label(focusText, systemImage: "leaf")
                .font(.system(size: 13.5, weight: .medium, design: .rounded))
                .foregroundStyle(.orange.opacity(0.92))
            if !recommendation.coachingNote.isEmpty && recommendation.coachingNote != focusText {
                Text(recommendation.coachingNote)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(.white.opacity(0.74))
                    .lineLimit(2)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 540)
    }

    // MARK: - Bottom Action Dock

    private var bottomActionDock: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button(action: onSkip) {
                    Label(Loc.t("common.skip", fallback: "Skip"), systemImage: "forward.fill")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.88))
                        .padding(.horizontal, 15)
                        .padding(.vertical, 10)
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.escape, modifiers: [])

                Button(Loc.t("hud.snooze5", fallback: "5 min")) {
                    onSnooze(5)
                }
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.88))
                .padding(.horizontal, 15)
                .padding(.vertical, 10)
                .glassEffect(.regular.interactive(), in: .capsule)
                .buttonStyle(.plain)

                Button {
                    session.isPaused.toggle()
                } label: {
                    Label(
                        session.isPaused
                            ? Loc.t("common.resume", fallback: "Resume")
                            : Loc.t("common.pause", fallback: "Pause"),
                        systemImage: session.isPaused ? "play.fill" : "pause.fill"
                    )
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.88))
                    .padding(.horizontal, 15)
                    .padding(.vertical, 10)
                    .glassEffect(.regular.interactive(), in: .capsule)
                }
                .buttonStyle(.plain)

                Button(action: onComplete) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                        if session.calmTimerMode && !canDismiss {
                            Text(Loc.t("tray.breakCompleteTitle", fallback: "Complete"))
                        } else {
                            Text(canDismiss
                                 ? Loc.t("tray.breakCompleteTitle", fallback: "Done — Back to work")
                                 : "\(Loc.t("tray.breakCompleteTitle", fallback: "Complete")) (\(secondsRemaining)s)")
                        }
                    }
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 10.5)
                    .glassEffect(.regular.tint(canDismiss ? .orange : .orange.opacity(0.55)).interactive(), in: .capsule)
                }
                .buttonStyle(.plain)

                Button(action: onNext) {
                    Label(Loc.t("hud.swap", fallback: "Another"), systemImage: "arrow.right.circle")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.88))
                        .padding(.horizontal, 15)
                        .padding(.vertical, 10)
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
                .buttonStyle(.plain)
            }
        }
        .onHover { hovering in
            isHoveringChrome = hovering
            if hovering { lastPointerMoveDate = Date() }
        }
    }

    private var shortcutLegend: some View {
        Text("Space Pause  ·  ↩ Done  ·  N Another  ·  S Snooze  ·  B Breath  ·  D Dhikr  ·  M Mute  ·  Esc Close")
            .font(.system(size: 12, weight: .regular, design: .rounded))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
    }

    // MARK: - Countdown & Phase Transitions

    private func startCountdown() {
        countdownTask?.cancel()
        countdownTask = Task { @MainActor in
            while !Task.isCancelled && elapsedSeconds < totalDuration {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { break }
                guard !session.isPaused else { continue }
                if elapsedSeconds < totalDuration {
                    elapsedSeconds += 1
                    let snap = currentPhaseSnapshot
                    if snap.index != lastAnnouncedPhaseIndex && elapsedSeconds < totalDuration {
                        announcePhaseIfNeeded(index: snap.index, isInitial: false)
                    }
                }
            }
            if !Task.isCancelled && elapsedSeconds >= totalDuration {
                if reduceMotion {
                    canDismiss = true
                } else {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        canDismiss = true
                    }
                }
                onCompletionReadyCue?()
            }
        }
    }

    private func announcePhaseIfNeeded(index: Int, isInitial: Bool) {
        guard index != lastAnnouncedPhaseIndex,
              index >= 0, index < phases.count else { return }
        lastAnnouncedPhaseIndex = index
        onPhaseCue?(phases[index], isInitial)
    }
}

/// Minimal serene ambient backdrop for secondary displays during a break.
struct BackdropView: View {
    var breathCadence: BreathCadence = .resonance446
    var onDismiss: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering: Bool = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion)) { context in
            let sample = breathCadence.sample(at: context.date.timeIntervalSinceReferenceDate)
            let openness = reduceMotion ? 0.55 : sample.openness

            ZStack {
                Color(red: 0.04, green: 0.05, blue: 0.07).opacity(0.88)

                RadialGradient(
                    colors: [
                        Color(hue: 0.08, saturation: 0.48, brightness: 0.28).opacity(0.16 + 0.18 * openness),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 60,
                    endRadius: 560
                )
                .scaleEffect(reduceMotion ? 1.0 : 0.94 + 0.20 * openness)

                VStack(spacing: 16) {
                    Circle()
                        .fill(Color.orange.opacity(0.14 + 0.14 * openness))
                        .frame(width: 88, height: 88)
                        .scaleEffect(reduceMotion ? 1.0 : 0.88 + 0.16 * openness)
                        .overlay {
                            Image(systemName: "figure.mind.and.body")
                                .font(.system(size: 32, weight: .light))
                                .foregroundStyle(.white.opacity(0.82))
                        }

                    Text(ContentText.breathStage(sample.stage).uppercased())
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .tracking(3.2)
                        .foregroundStyle(.white.opacity(0.68))

                    if let onDismiss {
                        Button(action: onDismiss) {
                            HStack(spacing: 6) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 12, weight: .semibold))
                                Text("\(Loc.t("common.close", fallback: "Close")) (Esc)")
                            }
                            .font(.system(size: 12.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.88))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .glassEffect(.regular.interactive(), in: .capsule)
                        }
                        .buttonStyle(.plain)
                        .opacity(isHovering || reduceMotion ? 1.0 : 0.32)
                        .animation(SukunMotion.standard(reduceMotion: reduceMotion), value: isHovering)
                        .padding(.top, 8)
                    }
                }
            }
            .ignoresSafeArea()
            .onHover { isHovering = $0 }
        }
    }
}

#Preview("Full-Screen Overlay") {
    let ex = ExerciseLibrary.exercises[1]
    let rec = BreakRecommendation(
        exercise: ex,
        fact: HealthFactLibrary.fact(for: ex.bodyRegion),
        coachingNote: "Release neck tension and reset upper-back posture.",
        focusCue: ex.safetyCue,
        generatedByAI: true
    )
    OverlayView(
        recommendation: rec,
        minHoldSeconds: 30,
        animateEntrance: false,
        onComplete: {},
        onSkip: {},
        onSnooze: { _ in },
        onNext: {}
    )
    .frame(width: 960, height: 760)
}
