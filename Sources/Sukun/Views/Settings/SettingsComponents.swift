import SukunCore
import SwiftUI

// MARK: - KeyPath Binding Helper (DRY)

extension AppCoordinator {
    func binding<Value>(_ keyPath: WritableKeyPath<ErgonomicPreferences, Value>) -> Binding<Value> {
        Binding(
            get: { self.preferences[keyPath: keyPath] },
            set: { newValue in
                self.updatePreferences { $0[keyPath: keyPath] = newValue }
            }
        )
    }
}

// MARK: - Cached Formatters (Avoiding Per-Render Allocations)

@MainActor
enum SettingsFormatters {
    private static let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private static let relativeDateFormatter = RelativeDateTimeFormatter()

    static func prayerClock(_ date: Date, preferences: PrayerPreferences) -> String {
        clockFormatter.timeZone = preferences.effectiveTimeZone
        return clockFormatter.string(from: date)
    }

    static func prayerCountdown(_ seconds: TimeInterval) -> String {
        let totalMins = max(0, Int(seconds / 60))
        if totalMins >= 60 {
            return "\(totalMins / 60)h \(totalMins % 60)m"
        }
        return "\(totalMins)m"
    }

    static func stretchCountdown(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%dm %02ds", total / 60, total % 60)
    }

    static func shortDuration(_ seconds: TimeInterval) -> String {
        let mins = Int(seconds / 60)
        if mins >= 60 {
            return "\(mins / 60)h \(mins % 60)m"
        }
        if mins >= 1 {
            return "\(mins)m"
        }
        return "\(max(1, Int(seconds)))s"
    }

    static func relativeDate(_ date: Date, relativeTo reference: Date = Date()) -> String {
        relativeDateFormatter.localizedString(for: date, relativeTo: reference)
    }
}

// MARK: - Reusable Badges & Chips

struct StatBadge: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                Text(title)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(.background.opacity(0.6)))
    }
}

struct SignalChip: View {
    let label: String
    let active: Bool

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(active ? Color.blue : Color.gray.opacity(0.4))
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 10, weight: .medium))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(.quaternary.opacity(0.6)))
    }
}

struct LearnedCountBadge: View {
    let label: String
    let count: Int
    let tint: Color

    var body: some View {
        VStack(spacing: 1) {
            Text("\(count)")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(count > 0 ? tint : .secondary)
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(.background.opacity(0.55)))
    }
}
