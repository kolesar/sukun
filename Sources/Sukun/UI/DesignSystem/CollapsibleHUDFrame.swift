import SukunCore
import SwiftUI

/// Shared layout constants for two-state collapsible floating HUDs.
enum CollapsibleHUDTokens {
    static let collapsedDimension: CGFloat = 64
}

/// Two-state ambient floating HUD container shared by Stretch/Eye-Reset and Prayer HUDs.
///
/// - **Expanded**: full Liquid Glass card (`expandedWidth` pt) with a quiet collapse chevron in the header.
/// - **Collapsed**: quiet 64×64 pt corner ambient token showing only the accent icon + compact label
///   (e.g., `30s`, `20s`, `13:30`) with NO dismiss button so the user can never accidentally dismiss a
///   reminder while shrinking it out of the way. Clicking the token re-expands the full card.
struct CollapsibleHUDFrame<ExpandedContent: View>: View {
    static var collapsedTokenSize: CGFloat { CollapsibleHUDTokens.collapsedDimension }

    let expandedWidth: CGFloat
    let accentColor: Color
    let compactSymbol: String
    let compactLabel: String
    let collapsedAccessibilityLabel: String
    @Binding var isCollapsed: Bool
    var onCollapsedChanged: ((Bool) -> Void)? = nil
    @ViewBuilder let expandedContent: () -> ExpandedContent

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var isTokenHovering: Bool = false

    var body: some View {
        Group {
            if isCollapsed {
                collapsedToken
            } else {
                expandedContent()
                    .padding(16)
                    .frame(width: expandedWidth)
                    .glassEffect(.regular, in: .rect(cornerRadius: 20))
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.86), value: isCollapsed)
    }

    private var collapsedToken: some View {
        Button {
            setCollapsed(false)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: compactSymbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(accentColor)
                Text(compactLabel)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(width: Self.collapsedTokenSize, height: Self.collapsedTokenSize)
            .glassEffect(.regular.tint(accentColor.opacity(isTokenHovering ? 0.24 : 0.14)), in: .rect(cornerRadius: 18))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        accentColor.opacity(contrast == .increased ? 0.78 : (isTokenHovering ? 0.55 : 0.35)),
                        lineWidth: contrast == .increased ? 1.5 : 1.0
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isTokenHovering = hovering
        }
        .help(Loc.t("hud.collapsedHint", fallback: "Click to expand"))
        .accessibilityLabel(collapsedAccessibilityLabel)
        .accessibilityHint(Loc.t("hud.expand", fallback: "Expand"))
    }

    private func setCollapsed(_ collapsed: Bool) {
        if reduceMotion {
            isCollapsed = collapsed
        } else {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                isCollapsed = collapsed
            }
        }
        onCollapsedChanged?(collapsed)
    }
}

/// Reusable quiet collapse chevron button placed in the top-trailing corner of expanded HUD headers.
struct HUDCollapseChevronButton: View {
    let onCollapse: () -> Void

    var body: some View {
        Button(action: onCollapse) {
            Image(systemName: "chevron.down.right")
                .font(.system(size: 11.5, weight: .semibold))
                .frame(width: 26, height: 26)
        }
        .buttonStyle(.glass)
        .accessibilityLabel(Loc.t("hud.collapse", fallback: "Collapse"))
        .help(Loc.t("hud.collapse", fallback: "Collapse"))
    }
}
