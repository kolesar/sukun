import SwiftUI

// MARK: - Atomic Design: Atoms

/// Uppercase section eyebrow adhering to the 12pt minimum floor.
struct SukunEyebrow: View {
    let text: String
    var color: Color = .secondary

    var body: some View {
        Text(text.uppercased())
            .font(SukunType.eyebrow)
            .tracking(0.8)
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Semantic live status dot with optional gentle pulse (disabled when Reduce Motion is enabled).
struct SukunStatusDot: View {
    let color: Color
    var size: CGFloat = 8
    var pulse: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isExpanded = false

    var body: some View {
        ZStack {
            if pulse && !reduceMotion {
                Circle()
                    .fill(color.opacity(0.28))
                    .frame(width: size * 2.1, height: size * 2.1)
                    .scaleEffect(isExpanded ? 1.15 : 0.75)
                    .opacity(isExpanded ? 0.15 : 0.65)
                    .animation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true), value: isExpanded)
                    .onAppear { isExpanded = true }
            }
            Circle()
                .fill(color)
                .frame(width: size, height: size)
        }
        .frame(width: size * 2, height: size * 2)
        .accessibilityHidden(true)
    }
}

/// Accessible pill badge (12pt minimum text, adaptive Increase Contrast border).
struct SukunBadge: View {
    let text: String
    var symbol: String? = nil
    var tint: Color = .accentColor

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: SukunSpace.xxs) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
            }
            Text(text)
                .font(SukunType.badge)
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, SukunSpace.sm)
        .padding(.vertical, SukunSpace.xxs)
        .background(
            Capsule(style: .continuous)
                .fill(tint.opacity(contrast == .increased ? 0.22 : 0.14))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(tint.opacity(contrast == .increased ? 0.55 : 0.24), lineWidth: 1)
        )
    }
}

/// Keyboard shortcut key cap (e.g. `⌃⌥B`, `Esc`, `Space`).
struct SukunKeyCap: View {
    let label: String

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Text(label)
            .font(.system(size: 12, weight: .medium, design: .monospaced))
            .foregroundStyle(.primary)
            .padding(.horizontal, SukunSpace.sm)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(contrast == .increased ? 0.14 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.primary.opacity(contrast == .increased ? 0.35 : 0.15), lineWidth: 1)
            )
    }
}

/// Standard hairline divider that strengthens under Increase Contrast.
struct SukunDivider: View {
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(contrast == .increased ? 0.28 : 0.09))
            .frame(height: 1)
    }
}

/// Lightweight wrapping flow layout (KISS, zero dependencies, LTR & RTL aware)
/// so multi-language button groups, chips, and badges wrap cleanly inside cards instead of overflowing.
struct SukunFlowLayout: Layout {
    var spacing: CGFloat = SukunSpace.sm
    var lineSpacing: CGFloat = SukunSpace.sm

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for subview in subviews {
            let itemProposal = maxWidth.isFinite
                ? ProposedViewSize(width: maxWidth, height: nil)
                : .unspecified
            let size = subview.sizeThatFits(itemProposal)

            if currentX > 0 && currentX + spacing + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + lineSpacing
                rowHeight = 0
            }

            if currentX > 0 {
                currentX += spacing
            }
            currentX += size.width
            rowHeight = max(rowHeight, size.height)
            usedWidth = max(usedWidth, currentX)
        }

        return CGSize(
            width: maxWidth.isFinite ? min(maxWidth, usedWidth) : usedWidth,
            height: currentY + rowHeight
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))

            if currentX > bounds.minX && currentX + spacing + size.width > bounds.maxX + 0.5 {
                currentX = bounds.minX
                currentY += rowHeight + lineSpacing
                rowHeight = 0
            }

            if currentX > bounds.minX {
                currentX += spacing
            }

            let clampedWidth = min(size.width, maxWidth)
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: clampedWidth, height: size.height)
            )
            currentX += clampedWidth
            rowHeight = max(rowHeight, size.height)
        }
    }
}
