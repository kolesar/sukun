import SukunCore
import SwiftUI

struct FloatingNudgeView: View {
    static let expandedWidth: CGFloat = 384

    let kind: BreakKind
    let recommendation: BreakRecommendation
    let reason: String
    let autoEscalateSeconds: Int
    let autoEscalates: Bool
    var initialCollapsed: Bool = false
    let onStartNow: () -> Void
    let onDoneEyeReset: () -> Void
    let onSnooze: (Int) -> Void
    var onSwapExercise: (() -> Void)? = nil
    let onSkip: () -> Void
    var onCollapsedChanged: ((Bool) -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    @State private var elapsedSeconds: Int = 0
    @State private var isHovering: Bool = false
    @State private var isCollapsed: Bool = false
    @State private var timer: Timer?

    init(
        kind: BreakKind,
        recommendation: BreakRecommendation,
        reason: String,
        autoEscalateSeconds: Int,
        autoEscalates: Bool,
        initialCollapsed: Bool = false,
        onStartNow: @escaping () -> Void,
        onDoneEyeReset: @escaping () -> Void,
        onSnooze: @escaping (Int) -> Void,
        onSwapExercise: (() -> Void)? = nil,
        onSkip: @escaping () -> Void,
        onCollapsedChanged: ((Bool) -> Void)? = nil
    ) {
        self.kind = kind
        self.recommendation = recommendation
        self.reason = reason
        self.autoEscalateSeconds = autoEscalateSeconds
        self.autoEscalates = autoEscalates
        self.initialCollapsed = initialCollapsed
        self.onStartNow = onStartNow
        self.onDoneEyeReset = onDoneEyeReset
        self.onSnooze = onSnooze
        self.onSwapExercise = onSwapExercise
        self.onSkip = onSkip
        self.onCollapsedChanged = onCollapsedChanged
        self._isCollapsed = State(initialValue: initialCollapsed)
    }

    private var showsCountdown: Bool {
        kind == .eyeReset2020 || autoEscalates
    }

    private var totalWindow: Int {
        kind == .eyeReset2020 ? 20 : max(5, autoEscalateSeconds)
    }

    private var remainingSeconds: Int {
        max(0, totalWindow - elapsedSeconds)
    }

    private var progress: Double {
        guard totalWindow > 0 else { return 0 }
        return min(1.0, Double(elapsedSeconds) / Double(totalWindow))
    }

    private var accentColor: Color {
        kind == .eyeReset2020 ? .cyan : .orange
    }

    private var iconSymbol: String {
        kind == .eyeReset2020 ? "eye.fill" : recommendation.exercise.bodyRegion.sfSymbol
    }

    private var compactTokenLabel: String {
        if kind == .eyeReset2020 {
            return remainingSeconds > 0 ? "\(remainingSeconds)s" : "✓"
        }
        return "\(recommendation.exercise.durationSeconds)s"
    }

    private var headerSubtitle: String {
        kind == .eyeReset2020
            ? ContentText.exerciseInstructions(recommendation.exercise)
            : recommendation.coachingNote
    }

    private var showsDistinctReasonStrip: Bool {
        let trimmedReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedReason.isEmpty else { return false }
        return trimmedReason.caseInsensitiveCompare(headerSubtitle.trimmingCharacters(in: .whitespacesAndNewlines)) != .orderedSame
    }

    private var postureMeta: String {
        if kind == .eyeReset2020 {
            return "20s · \(Loc.t("common.seated", fallback: "seated"))"
        }
        let stance = recommendation.exercise.requiresStanding
            ? Loc.t("common.standing", fallback: "standing")
            : Loc.t("common.seated", fallback: "seated")
        return "\(recommendation.exercise.durationSeconds)s · \(stance)"
    }

    var body: some View {
        CollapsibleHUDFrame(
            expandedWidth: Self.expandedWidth,
            accentColor: accentColor,
            compactSymbol: iconSymbol,
            compactLabel: compactTokenLabel,
            collapsedAccessibilityLabel: Loc.f(
                "hud.collapsedStretchA11y",
                ContentText.exerciseName(recommendation.exercise),
                fallback: "\(ContentText.exerciseName(recommendation.exercise)) reminder collapsed. Activate to expand."
            ),
            isCollapsed: $isCollapsed,
            onCollapsedChanged: onCollapsedChanged
        ) {
            expandedCardBody
        }
        .onHover { hovering in
            isHovering = hovering
        }
        .onAppear {
            startTimerIfNeeded()
        }
        .onDisappear {
            timer?.invalidate()
            timer = nil
        }
    }

    private var expandedCardBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: iconSymbol)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(accentColor)
                    .frame(width: 42, height: 42)
                    .glassEffect(.regular.tint(accentColor.opacity(0.22)), in: .circle)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(kind == .eyeReset2020
                             ? Loc.t("hud.eyebrowEye", fallback: "20-20-20 EYE RESET")
                             : ContentText.bodyRegion(recommendation.exercise.bodyRegion).uppercased())
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(accentColor)
                            .lineLimit(1)

                        Text("·")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)

                        Text(postureMeta)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        if recommendation.generatedByAI {
                            Image(systemName: "sparkles")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .accessibilityLabel("AI coach")
                        }
                    }

                    Text(ContentText.exerciseName(recommendation.exercise))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(headerSubtitle)
                        .font(.system(size: 12.5, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                HUDCollapseChevronButton {
                    collapseHUD()
                }
            }

            // Calm context strip (or countdown bar when Eye Reset / Auto-Escalate is active)
            if showsCountdown || showsDistinctReasonStrip {
                VStack(alignment: .leading, spacing: 5) {
                    if showsCountdown {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(.primary.opacity(contrast == .increased ? 0.22 : 0.10))
                                Capsule()
                                    .fill(accentColor)
                                    .frame(width: max(0, geo.size.width * progress))
                                    .animation(reduceMotion ? nil : .linear(duration: 0.9), value: progress)
                            }
                        }
                        .frame(height: 4)
                    }

                    HStack(spacing: 6) {
                        if showsDistinctReasonStrip {
                            Text(reason)
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }

                        Spacer(minLength: 6)

                        if kind == .eyeReset2020 {
                            Text(remainingSeconds > 0
                                 ? Loc.f("duration.seconds", remainingSeconds, fallback: "\(remainingSeconds)s")
                                 : Loc.t("tray.breakCompleteTitle", fallback: "Complete"))
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundStyle(remainingSeconds == 0 ? .cyan : .secondary)
                        } else if autoEscalates {
                            Text(isHovering
                                 ? Loc.t("common.pause", fallback: "Paused")
                                 : "\(remainingSeconds)s")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.secondary)
                        } else {
                            Text(Loc.t("status.untilNextReset", fallback: "Whenever you're ready"))
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            // Two-row balanced CTA layout (v1.3.1): full-width primary action + explicit secondary row
            VStack(spacing: 8) {
                if kind == .eyeReset2020 {
                    Button(action: onDoneEyeReset) {
                        Label(
                            remainingSeconds == 0
                                ? "\(Loc.t("overview.eyeReset", fallback: "Eyes Rested")) ✓"
                                : Loc.t("overview.eyeReset", fallback: "Eyes Rested"),
                            systemImage: "eye.fill"
                        )
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.cyan)

                    HStack(spacing: 8) {
                        Button(Loc.t("hud.remindIn5", fallback: "Remind me in 5 min")) {
                            onSnooze(5)
                        }
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.glass)

                        Button(Loc.t("hud.skipBreak", fallback: "Skip this break")) {
                            onSkip()
                        }
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.glass)
                    }
                } else {
                    HStack(spacing: 8) {
                        Button(action: onStartNow) {
                            Label(Loc.t("hud.startStretch", fallback: "Start stretch"), systemImage: "figure.cooldown")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.orange)

                        if let onSwapExercise {
                            Button(action: onSwapExercise) {
                                Label(Loc.t("hud.chooseAnother", fallback: "Choose another"), systemImage: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .lineLimit(1)
                            }
                            .buttonStyle(.glass)
                            .help(Loc.t("tooltip.swap", fallback: "Try a different exercise"))
                        }
                    }

                    HStack(spacing: 8) {
                        Button(Loc.t("hud.remindIn5", fallback: "Remind me in 5 min")) {
                            onSnooze(5)
                        }
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.glass)

                        Button(Loc.t("hud.skipBreak", fallback: "Skip this break")) {
                            onSkip()
                        }
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.glass)
                    }
                }
            }
        }
    }

    private func collapseHUD() {
        if reduceMotion {
            isCollapsed = true
        } else {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                isCollapsed = true
            }
        }
        onCollapsedChanged?(true)
    }

    private func startTimerIfNeeded() {
        timer?.invalidate()
        guard showsCountdown else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            Task { @MainActor in
                // Pause auto-escalation countdown while user is hovering or HUD is collapsed
                if kind != .eyeReset2020 && (isHovering || isCollapsed) {
                    return
                }
                if elapsedSeconds < totalWindow {
                    elapsedSeconds += 1
                }
            }
        }
    }
}

#Preview("Micro-Stretch HUD (Expanded)") {
    let ex = ExerciseLibrary.exercises[0]
    let rec = BreakRecommendation(
        exercise: ex,
        fact: HealthFactLibrary.fact(for: ex.bodyRegion),
        coachingNote: "Great moment to stretch after your meeting.",
        focusCue: ex.safetyCue,
        generatedByAI: true
    )
    FloatingNudgeView(
        kind: .microStretch,
        recommendation: rec,
        reason: "30 min of continuous desk work",
        autoEscalateSeconds: 25,
        autoEscalates: false,
        onStartNow: {},
        onDoneEyeReset: {},
        onSnooze: { _ in },
        onSwapExercise: {},
        onSkip: {}
    )
    .padding()
}

#Preview("20-20-20 Eye Reset HUD") {
    let ex = ExerciseLibrary.eyeReset
    let rec = BreakRecommendation(
        exercise: ex,
        fact: HealthFactLibrary.fact(for: ex.bodyRegion),
        coachingNote: ex.instructions,
        focusCue: ex.safetyCue,
        generatedByAI: false
    )
    FloatingNudgeView(
        kind: .eyeReset2020,
        recommendation: rec,
        reason: "20-20-20 visual tear-film & focus reset",
        autoEscalateSeconds: 20,
        autoEscalates: false,
        onStartNow: {},
        onDoneEyeReset: {},
        onSnooze: { _ in },
        onSkip: {}
    )
    .padding()
}
