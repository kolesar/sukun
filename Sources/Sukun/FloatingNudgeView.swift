import SukunCore
import SwiftUI

struct FloatingNudgeView: View {
    let kind: BreakKind
    let recommendation: BreakRecommendation
    let reason: String
    let autoEscalateSeconds: Int
    let autoEscalates: Bool
    let onStartNow: () -> Void
    let onDoneEyeReset: () -> Void
    let onSnooze: (Int) -> Void
    let onSkip: () -> Void

    @State private var elapsedSeconds: Int = 0
    @State private var isHovering: Bool = false
    @State private var timer: Timer?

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

    private var postureMeta: String {
        if kind == .eyeReset2020 {
            return "20s · Seated"
        }
        let stance = recommendation.exercise.requiresStanding ? "Standing" : "Seated"
        return "\(recommendation.exercise.durationSeconds)s · \(stance)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: iconSymbol)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(accentColor)
                    .frame(width: 42, height: 42)
                    .glassEffect(.regular.tint(accentColor.opacity(0.22)), in: .circle)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(kind == .eyeReset2020 ? "20-20-20 EYE RESET" : recommendation.exercise.bodyRegion.displayName.uppercased())
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(accentColor)

                        Text("·")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.tertiary)

                        Text(postureMeta)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)

                        if recommendation.generatedByAI {
                            Label("AI", systemImage: "sparkles")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Text(recommendation.exercise.name)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(kind == .eyeReset2020 ? "Look 20 ft away and take 5 slow, complete blinks." : recommendation.coachingNote)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Button(action: onSkip) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.glass)
                .accessibilityLabel("Dismiss")
                .help("Dismiss")
            }

            // Calm context strip (or countdown bar only when Eye Reset / Auto-Escalate is active)
            VStack(alignment: .leading, spacing: 5) {
                if showsCountdown {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(.primary.opacity(0.1))
                            Capsule()
                                .fill(accentColor)
                                .frame(width: max(0, geo.size.width * progress))
                                .animation(.linear(duration: 0.9), value: progress)
                        }
                    }
                    .frame(height: 4)
                }

                HStack(spacing: 6) {
                    Text(reason)
                        .font(.system(size: 10.5, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 6)

                    if kind == .eyeReset2020 {
                        Text(remainingSeconds > 0 ? "\(remainingSeconds)s left" : "Complete")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(remainingSeconds == 0 ? .cyan : .secondary)
                    } else if autoEscalates {
                        Text(isHovering ? "Paused" : "Full screen in \(remainingSeconds)s")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Whenever you're ready")
                            .font(.system(size: 10.5, design: .rounded))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            // Action buttons
            HStack(spacing: 8) {
                if kind == .eyeReset2020 {
                    Button(action: onDoneEyeReset) {
                        Label(remainingSeconds == 0 ? "Eyes Rested ✓" : "Eyes Rested", systemImage: "eye.fill")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.cyan)
                } else {
                    Button(action: onStartNow) {
                        Label("Start Now", systemImage: "figure.cooldown")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.orange)

                    Button("5m") {
                        onSnooze(5)
                    }
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .buttonStyle(.glass)
                    .help("Snooze 5 minutes")

                    Button("15m") {
                        onSnooze(15)
                    }
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .buttonStyle(.glass)
                    .help("Snooze 15 minutes")
                }

                Button("Skip") {
                    onSkip()
                }
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .buttonStyle(.glass)
            }
        }
        .padding(16)
        .frame(width: 368)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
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

    private func startTimerIfNeeded() {
        timer?.invalidate()
        guard showsCountdown else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            Task { @MainActor in
                // Pause auto-escalation countdown while user is hovering to read or click
                if kind != .eyeReset2020 && isHovering {
                    return
                }
                if elapsedSeconds < totalWindow {
                    elapsedSeconds += 1
                }
            }
        }
    }
}

#Preview("Micro-Stretch HUD (Calm)") {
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
