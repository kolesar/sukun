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

// MARK: - Reusable Badges & Chips (Enforcing 12pt Accessibility Floor)

struct StatBadge: View {
    let title: String
    let value: String
    let icon: String

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(title)
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: SukunRadius.chip, style: .continuous)
                .fill(.background.opacity(contrast == .increased ? 0.92 : 0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: SukunRadius.chip, style: .continuous)
                .strokeBorder(SukunColor.cardBorder(contrast: contrast), lineWidth: 1)
        )
    }
}

struct SignalChip: View {
    let label: String
    let active: Bool

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(active ? Color.blue : Color.gray.opacity(0.45))
                .frame(width: 7, height: 7)
            Text(label)
                .font(SukunType.captionMedium)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            Capsule().fill(.quaternary.opacity(contrast == .increased ? 0.85 : 0.6))
        )
        .overlay(
            Capsule().strokeBorder(SukunColor.cardBorder(contrast: contrast), lineWidth: 1)
        )
    }
}

struct LearnedCountBadge: View {
    let label: String
    let count: Int
    let tint: Color

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(spacing: 2) {
            Text("\(count)")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(count > 0 ? tint : .secondary)
            Text(label)
                .font(SukunType.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: SukunRadius.chip, style: .continuous)
                .fill(.background.opacity(contrast == .increased ? 0.9 : 0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: SukunRadius.chip, style: .continuous)
                .strokeBorder(SukunColor.cardBorder(contrast: contrast), lineWidth: 1)
        )
    }
}
