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

/// Accessible, overflow-proof setting row with clear visual hierarchy, subtitle, and trailing control.
/// Automatically stacks vertically if a localized title + control would exceed the card's width.
struct SukunSettingRow<Control: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let control: Control

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: SukunSpace.md) {
                labelStack
                    .frame(minWidth: 150, idealWidth: 200, maxWidth: .infinity, alignment: .leading)
                control
                    .fixedSize(horizontal: true, vertical: false)
            }

            VStack(alignment: .leading, spacing: SukunSpace.sm) {
                labelStack
                control
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 34, alignment: .leading)
    }

    private var labelStack: some View {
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
    }
}

/// Overflow-proof, WCAG-accessible SwiftUI segmented control molecule (DRY + HIG + RTL).
/// Avoids AppKit `NSSegmentedControl`'s fixed-intrinsic overflow on long localized labels
/// by sizing each segment proportionally and gracefully fitting inside its parent card.
struct SukunSegmentedControl<Option: Identifiable & Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    var fullWidth: Bool = false
    var accessibilityLabel: String = ""
    let label: (Option) -> String

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let isSelected = option == selection
                Button {
                    if reduceMotion {
                        selection = option
                    } else {
                        withAnimation(SukunMotion.standard(reduceMotion: false)) {
                            selection = option
                        }
                    }
                } label: {
                    Text(label(option))
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .frame(maxWidth: fullWidth ? .infinity : nil)
                        .background(
                            RoundedRectangle(cornerRadius: SukunRadius.chip - 2, style: .continuous)
                                .fill(isSelected ? Color.accentColor : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: SukunRadius.chip, style: .continuous)
                .fill(Color.primary.opacity(contrast == .increased ? 0.14 : 0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: SukunRadius.chip, style: .continuous)
                .strokeBorder(
                    Color.primary.opacity(contrast == .increased ? 0.34 : 0.10),
                    lineWidth: 1
                )
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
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
                .minimumScaleFactor(0.85)
            Text(value)
                .font(SukunType.metricMedium)
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(SukunType.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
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

/// Reusable inline action banner molecule (DRY + Fitts's Law + WCAG Increase Contrast)
/// used for discoverable permission prompts and update cues across Overview and the menu-bar popover.
struct SukunInlineBanner: View {
    let symbol: String
    let title: String
    let subtitle: String
    var tint: Color = .blue
    let actionLabel: String
    var isBusy: Bool = false
    var compact: Bool = false
    let onAction: () -> Void
    var onDismiss: (() -> Void)? = nil

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: compact ? 8 : SukunSpace.sm) {
            Image(systemName: symbol)
                .font(.system(size: compact ? 15 : 17, weight: .semibold))
                .foregroundStyle(tint)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(compact ? .system(size: 12, weight: .semibold, design: .rounded) : SukunType.bodyMedium)
                    .foregroundStyle(.primary)
                    .lineLimit(compact ? 2 : 2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(compact ? .system(size: 11) : SukunType.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(compact ? 2 : 3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            Button {
                onAction()
            } label: {
                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text(actionLabel)
                        .font(compact ? .system(size: 11.5, weight: .semibold, design: .rounded) : SukunType.captionMedium)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(tint)
            .controlSize(compact ? .small : .regular)
            .fixedSize(horizontal: true, vertical: false)
            .disabled(isBusy)

            if let onDismiss {
                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Dismiss for now")
                .accessibilityLabel("Dismiss banner")
            }
        }
        .padding(.horizontal, compact ? 10 : SukunSpace.md)
        .padding(.vertical, compact ? 8 : SukunSpace.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: compact ? 10 : SukunRadius.card, style: .continuous)
                .fill(tint.opacity(contrast == .increased ? 0.18 : 0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: compact ? 10 : SukunRadius.card, style: .continuous)
                .strokeBorder(tint.opacity(contrast == .increased ? 0.58 : 0.28), lineWidth: contrast == .increased ? 1.5 : 1)
        )
        .accessibilityElement(children: .contain)
    }
}
