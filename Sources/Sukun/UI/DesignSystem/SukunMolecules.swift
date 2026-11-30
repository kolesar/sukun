import SwiftUI

// MARK: - Atomic Design: Molecules

/// Standard grouped surface card honoring macOS native materials and Increase Contrast.
struct SukunCard<Content: View>: View {
    var padding: CGFloat = SukunSpace.lg
    var accentColor: Color? = nil
    @ViewBuilder let content: Content

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: SukunSpace.md) {
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: SukunRadius.card, style: .continuous)
                .fill(SukunColor.cardBackground(contrast: contrast))
        )
        .overlay(
            RoundedRectangle(cornerRadius: SukunRadius.card, style: .continuous)
                .strokeBorder(
                    accentColor.map { $0.opacity(contrast == .increased ? 0.6 : 0.28) }
                        ?? SukunColor.cardBorder(contrast: contrast),
                    lineWidth: contrast == .increased ? 1.5 : 1
                )
        )
    }
}

/// Accessible setting row with clear visual hierarchy, subtitle, and trailing control.
struct SukunSettingRow<Control: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let control: Control

    var body: some View {
        HStack(alignment: .center, spacing: SukunSpace.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(SukunType.bodyMedium)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: SukunSpace.sm)
            control
        }
        .frame(minHeight: 34)
    }
}

/// Compact stat tile displaying an eyebrow, tabular metric value, and supporting caption.
struct SukunStatTile: View {
    let label: String
    let value: String
    var detail: String? = nil
    var tint: Color = .primary

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: SukunSpace.xxs) {
            Text(label)
                .font(SukunType.captionMedium)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(SukunType.metricMedium)
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(SukunSpace.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: SukunRadius.control, style: .continuous)
                .fill(Color.primary.opacity(contrast == .increased ? 0.08 : 0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: SukunRadius.control, style: .continuous)
                .strokeBorder(SukunColor.cardBorder(contrast: contrast), lineWidth: 1)
        )
    }
}

/// Calm, non-judgmental empty state block.
struct SukunEmptyState: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: SukunSpace.xs) {
            HStack(spacing: SukunSpace.sm) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(SukunType.cardTitle)
                    .foregroundStyle(.primary)
            }
            Text(message)
                .font(SukunType.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, SukunSpace.xs)
    }
}
