import SukunCore
import SwiftUI

struct PrayerNudgeView: View {
    static let expandedWidth: CGFloat = 392

    let event: PrayerNotificationEvent
    let timeZone: TimeZone
    var initialCollapsed: Bool = false
    var referenceDate: Date? = nil
    let onMarkPrayed: () -> Void
    let onRemindIn15m: () -> Void
    let onDismiss: () -> Void
    var onCollapsedChanged: ((Bool) -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    @State private var isCollapsed: Bool = false
    @State private var currentTime: Date = Date()
    @State private var tickTimer: Timer?

    init(
        event: PrayerNotificationEvent,
        timeZone: TimeZone,
        initialCollapsed: Bool = false,
        referenceDate: Date? = nil,
        onMarkPrayed: @escaping () -> Void,
        onRemindIn15m: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        onCollapsedChanged: ((Bool) -> Void)? = nil
    ) {
        self.event = event
        self.timeZone = timeZone
        self.initialCollapsed = initialCollapsed
        self.referenceDate = referenceDate
        self.onMarkPrayed = onMarkPrayed
        self.onRemindIn15m = onRemindIn15m
        self.onDismiss = onDismiss
        self.onCollapsedChanged = onCollapsedChanged
        self._isCollapsed = State(initialValue: initialCollapsed)
        self._currentTime = State(initialValue: referenceDate ?? Date())
    }

    private var accentColor: Color {
        switch event.alertKind {
        case .prePrayer: return .teal
        case .prayerEntered: return .green
        case .windowClosingUrgent: return .orange
        }
    }

    private var formattedPrayerTime: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        formatter.timeZone = timeZone
        return formatter.string(from: event.entry.effectiveTime)
    }

    private var formattedWindowEnd: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        formatter.timeZone = timeZone
        return formatter.string(from: event.entry.windowEnd)
    }

    private var windowProgress: Double {
        event.entry.windowElapsedProgress(at: referenceDate ?? currentTime)
    }

    private var windowProgressPercent: Int {
        Int((windowProgress * 100.0).rounded())
    }

    var body: some View {
        CollapsibleHUDFrame(
            expandedWidth: Self.expandedWidth,
            accentColor: accentColor,
            compactSymbol: event.prayer.sfSymbol,
            compactLabel: formattedPrayerTime,
            collapsedAccessibilityLabel: Loc.f(
                "prayerHud.collapsedA11y",
                ContentText.prayerName(event.prayer),
                formattedPrayerTime,
                fallback: "\(ContentText.prayerName(event.prayer)) prayer reminder at \(formattedPrayerTime), collapsed. Activate to expand."
            ),
            isCollapsed: $isCollapsed,
            onCollapsedChanged: onCollapsedChanged
        ) {
            expandedCardBody
        }
        .onAppear {
            guard referenceDate == nil else { return }
            tickTimer?.invalidate()
            tickTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in
                Task { @MainActor in
                    currentTime = Date()
                }
            }
        }
        .onDisappear {
            tickTimer?.invalidate()
            tickTimer = nil
        }
    }

    private var expandedCardBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: event.prayer.sfSymbol)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(accentColor)
                    .frame(width: 42, height: 42)
                    .glassEffect(.regular.tint(accentColor.opacity(0.22)), in: .circle)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("\(Loc.t("prayerHud.eyebrow", fallback: "PRAYER FIRST")) · \(ContentText.prayerName(event.prayer).uppercased())")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(accentColor)
                            .lineLimit(1)

                        Text("·")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)

                        Text(formattedPrayerTime)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)

                        if event.isQuietMeetingDelivery {
                            Image(systemName: "bell.slash.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .accessibilityLabel("Quiet")
                        }
                    }

                    Text(event.headline)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(event.detail)
                        .font(.system(size: 12.5, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                HUDCollapseChevronButton {
                    collapseHUD()
                }
            }

            // Prayer window timeline + linear elapsed progress bar
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "clock")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Text("\(formattedPrayerTime) – \(formattedWindowEnd)")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if event.alertKind == .windowClosingUrgent {
                        Text(Loc.t("prayerPage.urgent", fallback: "Closing soon"))
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(.orange)
                    } else if windowProgress > 0 {
                        Text("\(windowProgressPercent)%")
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.primary.opacity(contrast == .increased ? 0.24 : 0.11))
                        Capsule()
                            .fill(accentColor)
                            .frame(width: max(windowProgress > 0 ? 4 : 0, geo.size.width * windowProgress))
                            .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: windowProgress)
                    }
                }
                .frame(height: 4.5)
                .accessibilityLabel(
                    Loc.f(
                        "prayerHud.windowProgress",
                        windowProgressPercent,
                        fallback: "\(windowProgressPercent)% of window elapsed"
                    )
                )
            }

            // Two-row balanced CTA layout (v1.3.1): full-width primary + explicit secondary row
            VStack(spacing: 8) {
                Button(action: onMarkPrayed) {
                    Label(Loc.t("prayerHud.markAsPrayed", fallback: "Mark as prayed"), systemImage: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(accentColor)

                HStack(spacing: 8) {
                    Button(Loc.t("hud.remindIn15", fallback: "Remind me in 15 min")) {
                        onRemindIn15m()
                    }
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .buttonStyle(.glass)

                    Button(Loc.t("prayerHud.dismissReminder", fallback: "Dismiss reminder")) {
                        onDismiss()
                    }
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .buttonStyle(.glass)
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
}

#Preview("Prayer Reminder HUD (Expanded)") {
    let now = Date()
    let entry = ResolvedPrayerEntry(
        prayer: .dhuhr,
        officialStart: now.addingTimeInterval(-3600),
        effectiveTime: now.addingTimeInterval(-3600),
        windowEnd: now.addingTimeInterval(2 * 3600),
        ruleApplied: .bosnianDhuhrDefault(),
        wasClampedToValidWindow: false,
        isDaylightSavingTime: true
    )
    let event = PrayerNotificationEvent(
        prayer: .dhuhr,
        alertKind: .prayerEntered,
        entry: entry,
        headline: "Time for Dhuhr (13:30)",
        detail: "Custom schedule active · Official Takvim start: 12:48. Pause for a mindful reset.",
        shouldPlaySound: true,
        isQuietMeetingDelivery: false
    )
    PrayerNudgeView(
        event: event,
        timeZone: .current,
        onMarkPrayed: {},
        onRemindIn15m: {},
        onDismiss: {}
    )
    .padding()
}
