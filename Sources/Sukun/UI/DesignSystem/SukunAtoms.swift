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
