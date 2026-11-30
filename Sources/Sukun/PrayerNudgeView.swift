import SukunCore
import SwiftUI

struct PrayerNudgeView: View {
    let event: PrayerNotificationEvent
    let timeZone: TimeZone
    let onMarkPrayed: () -> Void
    let onPauseStretches15m: () -> Void
    let onSnooze5m: () -> Void
    let onDismiss: () -> Void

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

    var body: some View {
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

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.glass)
                .accessibilityLabel(Loc.t("common.dismiss", fallback: "Dismiss"))
                .help(Loc.t("common.dismiss", fallback: "Dismiss"))
            }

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
                }
            }

            HStack(spacing: 8) {
                Button(action: onMarkPrayed) {
                    Label(Loc.t("popover.markPrayed", fallback: "Mark Prayed"), systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(accentColor)

                Button(Loc.t("prayerHud.pause15", fallback: "Pause 15m")) {
                    onPauseStretches15m()
                }
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .buttonStyle(.glass)
                .help("Pause stretch reminders for 15 minutes while you pray")

                Button(Loc.t("hud.snooze5", fallback: "5 min")) {
                    onSnooze5m()
                }
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .buttonStyle(.glass)
                .help("Remind again in 5 minutes")
            }
        }
        .padding(16)
        .frame(width: 392)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }
}

#Preview("Prayer Reminder HUD") {
    let now = Date()
    let entry = ResolvedPrayerEntry(
        prayer: .dhuhr,
        officialStart: now.addingTimeInterval(600),
        effectiveTime: now.addingTimeInterval(600),
        windowEnd: now.addingTimeInterval(4 * 3600),
        ruleApplied: .bosnianDhuhrDefault(),
        wasClampedToValidWindow: false,
        isDaylightSavingTime: true
    )
    let event = PrayerNotificationEvent(
        prayer: .dhuhr,
        alertKind: .prePrayer,
        entry: entry,
        headline: "Dhuhr in 10 min (13:30)",
        detail: "Custom schedule active · Official Takvim start: 12:48. Prepare for a mindful reset.",
        shouldPlaySound: true,
        isQuietMeetingDelivery: false
    )
    PrayerNudgeView(
        event: event,
        timeZone: .current,
        onMarkPrayed: {},
        onPauseStretches15m: {},
        onSnooze5m: {},
        onDismiss: {}
    )
    .padding()
}
