import AppKit
import SukunCore
import SwiftUI

// MARK: - Window Subclasses

final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    var onDismiss: (() -> Void)?
    var onQuit: (() -> Void)?

    override func sendEvent(_ event: NSEvent) {
        if handleEscapeOrCommandShortcut(event) { return }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if handleEscapeOrCommandShortcut(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onDismiss?()
            return
        }
        super.keyDown(with: event)
    }

    private func handleEscapeOrCommandShortcut(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return false }
        if event.keyCode == 53 {
            onDismiss?()
            return true
        }
        if event.modifierFlags.contains(.command),
           let chars = event.charactersIgnoringModifiers?.lowercased() {
            if chars == "w" || chars == "." {
                onDismiss?()
                return true
            } else if chars == "q" {
                if let onQuit {
                    onQuit()
                } else {
                    NSApp.terminate(nil)
                }
                return true
            }
        }
        return false
    }
}

final class NudgePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

// MARK: - Window & Presentation Manager (SRP)

/// Owns the macOS status bar item, slim menu-bar popover, dedicated Settings/Dashboard window,
/// first-run onboarding window, floating HUD panels, multi-monitor overlay windows,
/// and keyboard shortcut routing cleanly separated from domain coordination.
@MainActor
final class WindowManager: NSObject, NSPopoverDelegate, NSWindowDelegate {
    private unowned let coordinator: AppCoordinator

    private var statusItem: NSStatusItem!
    private var statusIconCache: [StatusIconStyle: NSImage] = [:]
    private var currentStatusIconStyle: StatusIconStyle?
    private var popover: NSPopover!
    private var popoverHostingController: NSHostingController<SettingsView>!
    private var popoverGlobalMouseMonitor: Any?
    private var popoverLocalEventMonitor: Any?

    private let dashboardRouter = DashboardRouter()
    private var dashboardWindow: NSWindow?
    private var onboardingWindow: NSWindow?

    private var nudgePanel: NudgePanel?
    private var prayerNudgePanel: NudgePanel?
    private var isNudgeCollapsed: Bool = false
    private var isPrayerCollapsed: Bool = false
    private var nudgeExpandedSize: NSSize = NSSize(width: FloatingNudgeView.expandedWidth, height: 184)
    private var prayerExpandedSize: NSSize = NSSize(width: PrayerNudgeView.expandedWidth, height: 196)
    private var overlayWindows: [NSWindow] = []
    private weak var interactiveOverlayWindow: OverlayWindow?
    private var currentOverlayRecommendation: BreakRecommendation?
    private var currentOverlaySession: OverlaySessionState?
    private var escapeMonitor: Any?
    private var overlayFailsafeTimer: Timer?

    var isOverlayVisible: Bool {
        !overlayWindows.isEmpty
    }

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        super.init()
    }

    // MARK: - Lifecycle Setup

    func installStatusBarAndPopover() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.autosaveName = "SukunStatusItem"
        if let button = statusItem.button {
            currentStatusIconStyle = .active
            button.image = statusIconImage(for: .active)
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleProportionallyDown
            button.action = #selector(togglePopover)
            button.target = self
        }

        let hostingController = NSHostingController(
            rootView: SettingsView(coordinator: coordinator) { [weak self] section in
                self?.openDashboardWindow(section: section)
            }
        )
        // Disable SwiftUI->AppKit min/intrinsic/max constraint propagation so dynamic
        // content never fights NSPopover.contentSize or clips/freezes.
        hostingController.sizingOptions = []
        hostingController.preferredContentSize = SettingsLayout.popoverSize
        popoverHostingController = hostingController

        popover = NSPopover()
        popover.contentSize = SettingsLayout.popoverSize
        popover.behavior = .applicationDefined
        popover.animates = false
        popover.delegate = self
        popover.contentViewController = hostingController
    }

    func tearDown() {
        closePopover()
        dashboardWindow?.close()
        dashboardWindow = nil
        onboardingWindow?.close()
        onboardingWindow = nil
        dismissNudgeHUD()
        dismissPrayerHUD()
        dismissOverlay()
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
        }
    }

    // MARK: - Dedicated Settings / Dashboard & Onboarding Windows

    func openDashboardWindow(section: DashboardSection = .overview) {
        closePopover()
        dashboardRouter.selectedSection = section

        if let existing = dashboardWindow {
            existing.title = coordinator.localization.t("app.name", fallback: "Sukun")
            NSApp.setActivationPolicy(.regular)
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let rootView = SukunDashboardView(
            coordinator: coordinator,
            router: dashboardRouter,
            onReplayOnboarding: { [weak self] in
                self?.showOnboardingWindow()
            }
        )
        let hostingController = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hostingController)
        window.title = coordinator.localization.t("app.name", fallback: "Sukun")
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(NSSize(width: 880, height: 660))
        window.minSize = NSSize(width: 760, height: 560)
        window.center()
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView?.userInterfaceLayoutDirection = coordinator.localization.isRightToLeft ? .rightToLeft : .leftToRight
        dashboardWindow = window

        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func showOnboardingWindow() {
        closePopover()
        if let existing = onboardingWindow {
            existing.title = coordinator.localization.t("window.onboarding", fallback: "Welcome to Sukun")
            NSApp.setActivationPolicy(.regular)
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let rootView = OnboardingView(coordinator: coordinator) { [weak self] in
            self?.onboardingWindow?.close()
            self?.onboardingWindow = nil
            self?.restoreAccessoryPolicyIfAppropriate()
        }
        let hostingController = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hostingController)
        window.title = coordinator.localization.t("window.onboarding", fallback: "Welcome to Sukun")
        window.styleMask = [.titled, .closable]
        window.setContentSize(NSSize(width: 520, height: 500))
        window.center()
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView?.userInterfaceLayoutDirection = coordinator.localization.isRightToLeft ? .rightToLeft : .leftToRight
        onboardingWindow = window

        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    nonisolated func windowWillClose(_ notification: Notification) {
        let closingWindow = notification.object as? NSWindow
        Task { @MainActor [weak self] in
            guard let self else { return }
            if closingWindow === self.onboardingWindow {
                self.onboardingWindow = nil
                if !self.coordinator.preferences.hasCompletedOnboarding {
                    self.coordinator.updatePreferences { $0.hasCompletedOnboarding = true }
                }
            }
            // Defer policy check one runloop tick so window.isVisible updates first
            DispatchQueue.main.async { [weak self] in
                self?.restoreAccessoryPolicyIfAppropriate()
            }
        }
    }

    private func restoreAccessoryPolicyIfAppropriate() {
        let hasVisibleStandardWindow =
            (dashboardWindow?.isVisible == true)
            || (onboardingWindow?.isVisible == true)
            || !overlayWindows.isEmpty
        if !hasVisibleStandardWindow {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    // MARK: - Slim Menu-Bar Popover

    @objc func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            closePopover()
        } else {
            showPopover(relativeTo: button)
        }
    }

    private func showPopover(relativeTo button: NSStatusBarButton) {
        popoverHostingController.preferredContentSize = SettingsLayout.popoverSize
        popover.contentSize = SettingsLayout.popoverSize
        installPopoverDismissMonitors()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func closePopover() {
        removePopoverDismissMonitors()
        if popover?.isShown == true {
            popover.performClose(nil)
        }
    }

    nonisolated func popoverDidClose(_ notification: Notification) {
        Task { @MainActor [weak self] in
            self?.removePopoverDismissMonitors()
        }
    }

    private func installPopoverDismissMonitors() {
        removePopoverDismissMonitors()

        popoverGlobalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.closePopover()
            }
        }

        popoverLocalEventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .keyDown]
        ) { [weak self] event in
            guard let self, self.popover?.isShown == true else { return event }

            if event.type == .keyDown {
                if event.keyCode == 53,
                   let popoverWindow = self.popover.contentViewController?.view.window,
                   NSApp.keyWindow === popoverWindow {
                    self.closePopover()
                    return nil
                }
                if event.modifierFlags.contains(.command),
                   event.charactersIgnoringModifiers == "," {
                    self.openDashboardWindow(section: .general)
                    return nil
                }
                return event
            }

            let popoverWindow = self.popover.contentViewController?.view.window
            let statusWindow = self.statusItem.button?.window
            if let eventWindow = event.window,
               eventWindow !== popoverWindow,
               eventWindow !== statusWindow,
               !eventWindow.className.contains("Menu") {
                self.closePopover()
            }
            return event
        }
    }

    private func removePopoverDismissMonitors() {
        if let monitor = popoverGlobalMouseMonitor {
            NSEvent.removeMonitor(monitor)
            popoverGlobalMouseMonitor = nil
        }
        if let monitor = popoverLocalEventMonitor {
            NSEvent.removeMonitor(monitor)
            popoverLocalEventMonitor = nil
        }
    }

    func handleActiveAppResigned() {
        closePopover()
        guard !overlayWindows.isEmpty else { return }
        let kind = currentOverlayRecommendation?.exercise.breakKind ?? .microStretch
        coordinator.skipPendingBreak(kind: kind)
    }

    func handleMenuCloseCommand() {
        if let kind = currentOverlayRecommendation?.exercise.breakKind {
            coordinator.skipPendingBreak(kind: kind)
        } else if dashboardWindow?.isKeyWindow == true {
            dashboardWindow?.close()
        } else if onboardingWindow?.isKeyWindow == true {
            onboardingWindow?.close()
        } else {
            dismissNudgeHUD()
            dismissOverlay()
        }
    }

    // MARK: - Status Bar Telemetry Display

    private enum StatusIconStyle: Hashable {
        case active
        case breakReady
        case prayerReady
        case paused
        case away
        case offDuty

        var symbolName: String {
            switch self {
            case .active, .paused:
                return "figure.walk"
            case .breakReady:
                return "figure.cooldown"
            case .prayerReady:
                return "moon.stars.fill"
            case .away:
                return "figure.walk.arrival"
            case .offDuty:
                return "figure.stand"
            }
        }

        var baseAlpha: CGFloat {
            switch self {
            case .active, .breakReady, .prayerReady:
                return 1.0
            case .paused:
                return 0.68
            case .away:
                return 0.65
            case .offDuty:
                return 0.48
            }
        }

        var hasBadge: Bool {
            self == .paused || self == .breakReady || self == .prayerReady
        }
    }

    func updateStatusButton(
        mode: ActivityMode,
        secondsUntilStretch: TimeInterval,
        prayerStatus: PrayerStatusSnapshot
    ) {
        guard let button = statusItem?.button else { return }
        let isPrayerReady = prayerNudgePanel != nil
            || prayerStatus.isPrayerReadyForStatusIcon(preferences: coordinator.preferences.prayer)
        let style = statusIconStyle(for: mode, isPrayerReady: isPrayerReady)
        if style != currentStatusIconStyle {
            currentStatusIconStyle = style
            button.image = statusIconImage(for: style)
        }
        let mins = max(0, Int(secondsUntilStretch / 60))
        let updateSuffix: String
        if let update = coordinator.updates.availableUpdate {
            updateSuffix = " · Update \(update.displayVersion) available"
        } else {
            updateSuffix = ""
        }
        if coordinator.preferences.prayer.isEnabled,
           let nextPrayer = prayerStatus.nextPrayer,
           let untilPrayer = prayerStatus.timeUntilNextPrayer {
            let pMins = max(0, Int(untilPrayer / 60))
            let prayerText = pMins >= 60 ? "\(pMins / 60)h \(pMins % 60)m" : "\(pMins)m"
            button.toolTip = "Sukun — \(mode.statusTitle) (stretch ~\(mins)m · \(ContentText.prayerName(nextPrayer.prayer)) in \(prayerText))\(updateSuffix)"
        } else {
            button.toolTip = "Sukun — \(mode.statusTitle) (next stretch ~\(mins)m)\(updateSuffix)"
        }
    }

    private func statusIconStyle(for mode: ActivityMode, isPrayerReady: Bool) -> StatusIconStyle {
        switch mode {
        case .working:
            return isPrayerReady ? .prayerReady : .active
        case .nudgePending, .waitingForTypingLull, .inBreak:
            return .breakReady
        case .deferredInMeeting, .offDuty(.pausedByUser):
            return .paused
        case .away:
            return .away
        case .offDuty:
            return .offDuty
        }
    }

    private func statusIconImage(for style: StatusIconStyle) -> NSImage? {
        if let cached = statusIconCache[style] {
            return cached
        }

        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
        guard let baseSymbol = NSImage(systemSymbolName: style.symbolName, accessibilityDescription: "Sukun")?
            .withSymbolConfiguration(symbolConfig) else {
            return nil
        }

        let canvasSize = NSSize(width: 18, height: 18)
        let image = NSImage(size: canvasSize, flipped: false) { rect in
            let maxDimension: CGFloat = 16.0
            let scale = min(1.0, maxDimension / max(baseSymbol.size.width, baseSymbol.size.height, 1.0))
            let drawSize = NSSize(width: baseSymbol.size.width * scale, height: baseSymbol.size.height * scale)
            let xOffset: CGFloat = style.hasBadge ? -2.0 : 0.0
            let drawRect = NSRect(
                x: ((rect.width - drawSize.width) / 2.0 + xOffset).rounded(),
                y: ((rect.height - drawSize.height) / 2.0).rounded(),
                width: drawSize.width,
                height: drawSize.height
            )

            baseSymbol.draw(
                in: drawRect,
                from: .zero,
                operation: .sourceOver,
                fraction: style.baseAlpha
            )

            guard let cgContext = NSGraphicsContext.current?.cgContext else {
                return true
            }

            switch style {
            case .paused:
                let barWidth: CGFloat = 2.0
                let barHeight: CGFloat = 6.0
                let barGap: CGFloat = 2.0
                let totalWidth = barWidth * 2 + barGap
                let badgeX: CGFloat = 11.0
                let badgeY: CGFloat = 2.0

                // Clear a crisp halo so the pause bars never collide with the base figure.
                cgContext.saveGState()
                cgContext.setBlendMode(.clear)
                let knockout = NSRect(
                    x: badgeX - 1.0,
                    y: badgeY - 1.0,
                    width: totalWidth + 2.0,
                    height: barHeight + 2.0
                )
                NSBezierPath(roundedRect: knockout, xRadius: 1.5, yRadius: 1.5).fill()
                cgContext.restoreGState()

                NSColor.black.setFill()
                let leftBar = NSRect(x: badgeX, y: badgeY, width: barWidth, height: barHeight)
                let rightBar = NSRect(x: badgeX + barWidth + barGap, y: badgeY, width: barWidth, height: barHeight)
                NSBezierPath(roundedRect: leftBar, xRadius: 0.5, yRadius: 0.5).fill()
                NSBezierPath(roundedRect: rightBar, xRadius: 0.5, yRadius: 0.5).fill()

            case .breakReady, .prayerReady:
                let dotSize: CGFloat = 4.0
                let dotX: CGFloat = 13.0
                let dotY: CGFloat = 2.0

                cgContext.saveGState()
                cgContext.setBlendMode(.clear)
                let knockout = NSRect(
                    x: dotX - 1.0,
                    y: dotY - 1.0,
                    width: dotSize + 2.0,
                    height: dotSize + 2.0
                )
                NSBezierPath(ovalIn: knockout).fill()
                cgContext.restoreGState()

                NSColor.black.setFill()
                NSBezierPath(ovalIn: NSRect(x: dotX, y: dotY, width: dotSize, height: dotSize)).fill()

            case .active, .away, .offDuty:
                break
            }

            return true
        }
        image.isTemplate = true
        statusIconCache[style] = image
        return image
    }

    // MARK: - Floating Nudge HUDs (Collapsible Two-State Ambient Panels)

    func showNudgeHUD(kind: BreakKind, recommendation: BreakRecommendation, reason: String) {
        dismissNudgeHUD()
        guard overlayWindows.isEmpty else { return }

        isNudgeCollapsed = false
        let view = FloatingNudgeView(
            kind: kind,
            recommendation: recommendation,
            reason: reason,
            autoEscalateSeconds: coordinator.preferences.nudgeAutoEscalateSeconds,
            autoEscalates: coordinator.preferences.autoEscalateToFullScreen,
            onStartNow: { [weak self] in
                self?.dismissNudgeHUD()
                self?.coordinator.startRecommendedBreak(recommendation)
            },
            onDoneEyeReset: { [weak self] in
                self?.coordinator.completeBreak(exercise: ExerciseLibrary.eyeReset)
            },
            onSnooze: { [weak self] mins in
                self?.coordinator.snooze(minutes: mins)
            },
            onSwapExercise: kind == .eyeReset2020 ? nil : { [weak self] in
                self?.coordinator.swapHUDExercise(
                    currentExerciseID: recommendation.exercise.id,
                    kind: kind,
                    reason: reason
                )
            },
            onSkip: { [weak self] in
                self?.coordinator.skipPendingBreak(kind: kind)
            },
            onCollapsedChanged: { [weak self] collapsed in
                self?.isNudgeCollapsed = collapsed
                self?.repositionFloatingHUDs(animated: true)
            }
        )
        .environment(\.layoutDirection, coordinator.localization.layoutDirection)

        let built = makeFloatingPanel(
            rootView: view,
            width: FloatingNudgeView.expandedWidth,
            minHeight: 180,
            bottomAnchorY: nil
        )
        nudgeExpandedSize = built.expandedSize
        nudgePanel = built.panel
        repositionFloatingHUDs(animated: false)
    }

    func dismissNudgeHUD() {
        nudgePanel?.close()
        nudgePanel = nil
        isNudgeCollapsed = false
        repositionFloatingHUDs(animated: true)
    }

    func showPrayerHUD(event: PrayerNotificationEvent) {
        dismissPrayerHUD()

        isPrayerCollapsed = false
        let view = PrayerNudgeView(
            event: event,
            timeZone: coordinator.preferences.prayer.effectiveTimeZone,
            onMarkPrayed: { [weak self] in
                self?.coordinator.markPrayerCompleted(event.prayer)
            },
            onRemindIn15m: { [weak self] in
                self?.coordinator.snoozePrayer(event.prayer, minutes: 15)
            },
            onDismiss: { [weak self] in
                self?.dismissPrayerHUD()
            },
            onCollapsedChanged: { [weak self] collapsed in
                self?.isPrayerCollapsed = collapsed
                self?.repositionFloatingHUDs(animated: true)
            }
        )
        .environment(\.layoutDirection, coordinator.localization.layoutDirection)

        let stackedBottomY = nudgePanel.map { $0.frame.maxY + 12 }
        let built = makeFloatingPanel(
            rootView: view,
            width: PrayerNudgeView.expandedWidth,
            minHeight: 192,
            bottomAnchorY: stackedBottomY
        )
        prayerExpandedSize = built.expandedSize
        prayerNudgePanel = built.panel
        repositionFloatingHUDs(animated: false)
    }

    func dismissPrayerHUD() {
        prayerNudgePanel?.close()
        prayerNudgePanel = nil
        isPrayerCollapsed = false
    }

    /// Re-computes bottom-right corner frames for both Stretch/Eye and Prayer HUDs whenever
    /// either panel collapses to its 64×64 ambient token, expands back, or is dismissed.
    private func repositionFloatingHUDs(animated: Bool) {
        guard nudgePanel != nil || prayerNudgePanel != nil else { return }
        let targetScreen = screenUnderMouseOrMain()
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let edgeMargin: CGFloat = 20
        let stackGap: CGFloat = 12
        let tokenSize = CollapsibleHUDFrame<EmptyView>.collapsedTokenSize

        var nextBottomY = visibleFrame.minY + edgeMargin
        var updates: [(NudgePanel, NSRect)] = []

        if let panel = nudgePanel {
            let targetSize = isNudgeCollapsed
                ? NSSize(width: tokenSize, height: tokenSize)
                : nudgeExpandedSize
            let frame = NSRect(
                x: visibleFrame.maxX - targetSize.width - edgeMargin,
                y: nextBottomY,
                width: targetSize.width,
                height: targetSize.height
            )
            updates.append((panel, frame))
            nextBottomY = frame.maxY + stackGap
        }

        if let panel = prayerNudgePanel {
            let targetSize = isPrayerCollapsed
                ? NSSize(width: tokenSize, height: tokenSize)
                : prayerExpandedSize
            let frame = NSRect(
                x: visibleFrame.maxX - targetSize.width - edgeMargin,
                y: nextBottomY,
                width: targetSize.width,
                height: targetSize.height
            )
            updates.append((panel, frame))
        }

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if animated && !reduceMotion {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                for (panel, frame) in updates {
                    panel.animator().setFrame(frame, display: true)
                    panel.contentView?.frame = NSRect(origin: .zero, size: frame.size)
                }
            }
        } else {
            for (panel, frame) in updates {
                panel.setFrame(frame, display: true)
                panel.contentView?.frame = NSRect(origin: .zero, size: frame.size)
            }
        }
    }

    private func makeFloatingPanel<Content: View>(
        rootView: Content,
        width: CGFloat,
        minHeight: CGFloat,
        bottomAnchorY: CGFloat?
    ) -> (panel: NudgePanel, expandedSize: NSSize) {
        let hostingView = PassthroughHostingView(rootView: rootView)
        // Measure intrinsic height at the exact fixed width so multi-line text never clips bottom actions.
        hostingView.frame = NSRect(x: 0, y: 0, width: width, height: 600)
        hostingView.layoutSubtreeIfNeeded()
        let fittedHeight = hostingView.fittingSize.height
        let height = ceil(max(minHeight, fittedHeight))
        let expandedSize = NSSize(width: width, height: height)

        let targetScreen = screenUnderMouseOrMain()
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let finalOriginY = bottomAnchorY ?? (visibleFrame.minY + 20)
        let originX = visibleFrame.maxX - width - 20
        let finalRect = NSRect(x: originX, y: finalOriginY, width: width, height: height)
        let startRect = NSRect(x: originX, y: finalOriginY - 12, width: width, height: height)

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        let panel = NudgePanel(
            contentRect: reduceMotion ? finalRect : startRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.alphaValue = reduceMotion ? 1.0 : 0
        hostingView.frame = NSRect(x: 0, y: 0, width: width, height: height)
        panel.contentView = hostingView
        panel.orderFrontRegardless()

        if !reduceMotion {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.24
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(finalRect, display: true)
                panel.animator().alphaValue = 1.0
            }
        }

        return (panel, expandedSize)
    }

    // MARK: - Full-Screen Overlay Windows

    func showOverlay(recommendation: BreakRecommendation) {
        dismissNudgeHUD()
        closePopover()

        currentOverlayRecommendation = recommendation

        // Update existing overlay in-place when switching exercises ("Another") to avoid flicker
        if !overlayWindows.isEmpty, let interactiveWindow = interactiveOverlayWindow {
            let session = currentOverlaySession ?? makeOverlaySessionState()
            session.isPaused = false
            session.dhikrLanguage = coordinator.preferences.prayer.dhikrLanguage
            session.appLanguageCode = coordinator.localization.activeLanguageCode
            currentOverlaySession = session
            interactiveWindow.contentView = PassthroughHostingView(
                rootView: makeOverlayView(recommendation: recommendation, animateEntrance: false, session: session)
                    .environment(\.layoutDirection, coordinator.localization.layoutDirection)
            )
            interactiveWindow.makeKeyAndOrderFront(nil)
            interactiveWindow.makeFirstResponder(interactiveWindow.contentView)
            resetOverlayFailsafeTimer(for: recommendation)
            return
        }

        let session = makeOverlaySessionState()
        currentOverlaySession = session

        NSApp.setActivationPolicy(.regular)

        let interactiveScreen = screenUnderMouseOrMain()
        var interactiveWindow: OverlayWindow?

        for screen in NSScreen.screens {
            let window = OverlayWindow(
                contentRect: screen.frame,
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            window.level = .modalPanel
            window.isOpaque = false
            window.backgroundColor = .clear
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.ignoresMouseEvents = false
            window.hasShadow = false
            window.isReleasedWhenClosed = false
            window.onDismiss = { [weak self] in
                let kind = self?.currentOverlayRecommendation?.exercise.breakKind ?? .microStretch
                self?.coordinator.skipPendingBreak(kind: kind)
            }
            window.onQuit = {
                NSApp.terminate(nil)
            }

            if screen == interactiveScreen {
                interactiveWindow = window
                interactiveOverlayWindow = window
                window.contentView = PassthroughHostingView(
                    rootView: makeOverlayView(recommendation: recommendation, animateEntrance: true, session: session)
                        .environment(\.layoutDirection, coordinator.localization.layoutDirection)
                )
            } else {
                window.contentView = PassthroughHostingView(
                    rootView: BackdropView(
                        breathCadence: session.breathCadence,
                        onDismiss: { [weak self] in
                            let kind = self?.currentOverlayRecommendation?.exercise.breakKind ?? .microStretch
                            self?.coordinator.skipPendingBreak(kind: kind)
                        }
                    )
                )
            }

            window.orderFront(nil)
            overlayWindows.append(window)
        }

        interactiveWindow?.makeKeyAndOrderFront(nil)
        if let interactiveWindow {
            interactiveWindow.makeFirstResponder(interactiveWindow.contentView)
        }
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async { [weak self, weak interactiveWindow] in
            guard let self, !self.overlayWindows.isEmpty, let interactiveWindow else { return }
            NSApp.activate(ignoringOtherApps: true)
            interactiveWindow.makeKeyAndOrderFront(nil)
            interactiveWindow.makeFirstResponder(interactiveWindow.contentView)
        }

        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handleOverlayKeyDown(event) ? nil : event
        }

        resetOverlayFailsafeTimer(for: recommendation)
    }

    func dismissOverlay() {
        overlayFailsafeTimer?.invalidate()
        overlayFailsafeTimer = nil
        coordinator.stopOverlayAudio()
        if let monitor = escapeMonitor {
            NSEvent.removeMonitor(monitor)
            escapeMonitor = nil
        }
        interactiveOverlayWindow = nil
        currentOverlayRecommendation = nil
        currentOverlaySession = nil
        let windowsToClose = overlayWindows
        overlayWindows.removeAll()
        for window in windowsToClose {
            window.close()
        }
        restoreAccessoryPolicyIfAppropriate()
    }

    // MARK: - Overlay Session & Shortcut Builders

    private func makeOverlaySessionState() -> OverlaySessionState {
        OverlaySessionState(
            breathCadence: coordinator.preferences.breathCadence,
            voiceCoachEnabled: coordinator.preferences.voiceCoachEnabled,
            calmTimerMode: coordinator.preferences.calmTimerMode,
            showDhikr: coordinator.preferences.prayer.showDhikrInStretchOverlay,
            dhikrLanguage: coordinator.preferences.prayer.dhikrLanguage,
            appLanguageCode: coordinator.localization.activeLanguageCode,
            currentDhikr: coordinator.prayer.pickInitialOverlayDhikr(
                mode: coordinator.preferences.prayer.dhikrRotationMode,
                preferredCategories: coordinator.preferredDhikrCategories()
            )
        )
    }

    private func makeOverlayView(
        recommendation: BreakRecommendation,
        animateEntrance: Bool,
        session: OverlaySessionState
    ) -> OverlayView {
        OverlayView(
            recommendation: recommendation,
            minHoldSeconds: coordinator.preferences.minHoldSeconds,
            animateEntrance: animateEntrance,
            session: session,
            onComplete: { [weak self] in
                self?.coordinator.completeBreak(exercise: recommendation.exercise)
            },
            onSkip: { [weak self] in
                self?.coordinator.skipPendingBreak(kind: recommendation.exercise.breakKind)
            },
            onSnooze: { [weak self] mins in
                self?.coordinator.snooze(minutes: mins)
            },
            onNext: { [weak self] in
                self?.coordinator.requestAnotherExercise(currentExerciseID: recommendation.exercise.id)
            },
            onPhaseCue: { [weak self, weak session] phase, isInitial in
                guard let self, let session else { return }
                self.coordinator.playPhaseCue(phase, isInitial: isInitial, sessionMuted: session.sessionMuted)
            },
            onCompletionReadyCue: { [weak self, weak session] in
                guard let self, let session else { return }
                self.coordinator.playCompletionReadyCue(sessionMuted: session.sessionMuted)
            },
            onPauseChanged: { [weak self] paused in
                guard let self else { return }
                if paused {
                    self.overlayFailsafeTimer?.invalidate()
                    self.coordinator.stopOverlayAudio()
                } else if let currentRec = self.currentOverlayRecommendation {
                    self.resetOverlayFailsafeTimer(for: currentRec)
                }
            },
            onToggleBreathCadence: { [weak self] cadence in
                self?.coordinator.updatePreferences { $0.breathCadence = cadence }
            },
            onToggleVoiceCoach: { [weak self] enabled in
                self?.coordinator.updatePreferences { $0.voiceCoachEnabled = enabled }
                if !enabled {
                    self?.coordinator.stopOverlayAudio()
                }
            },
            onToggleCalmTimer: { [weak self] calm in
                self?.coordinator.updatePreferences { $0.calmTimerMode = calm }
            },
            onToggleDhikr: { [weak self] enabled in
                self?.coordinator.updatePreferences { $0.prayer.showDhikrInStretchOverlay = enabled }
            },
            onNextDhikr: { [weak self, weak session] in
                guard let self, let session else { return }
                session.currentDhikr = self.coordinator.prayer.nextOverlayDhikr(after: session.currentDhikr.id)
            }
        )
    }

    private func resetOverlayFailsafeTimer(for recommendation: BreakRecommendation) {
        let minHold = coordinator.preferences.minHoldSeconds
        let failsafeSeconds = TimeInterval(max(recommendation.exercise.durationSeconds, minHold) + 60)
        overlayFailsafeTimer?.invalidate()
        overlayFailsafeTimer = Timer.scheduledTimer(withTimeInterval: failsafeSeconds, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard self?.currentOverlaySession?.isPaused != true else { return }
                let kind = self?.currentOverlayRecommendation?.exercise.breakKind ?? recommendation.exercise.breakKind
                self?.coordinator.skipPendingBreak(kind: kind)
            }
        }
    }

    private func handleOverlayKeyDown(_ event: NSEvent) -> Bool {
        guard let currentRec = currentOverlayRecommendation else { return false }
        let currentKind = currentRec.exercise.breakKind

        if event.keyCode == 53 {
            coordinator.skipPendingBreak(kind: currentKind)
            return true
        }

        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if event.modifierFlags.contains(.command) {
            if chars == "w" || chars == "." {
                coordinator.skipPendingBreak(kind: currentKind)
                return true
            } else if chars == "q" {
                NSApp.terminate(nil)
                return true
            }
            return false
        }

        let disallowedModifiers: NSEvent.ModifierFlags = [.control, .option, .command]
        guard event.modifierFlags.intersection(disallowedModifiers).isEmpty else {
            return false
        }

        switch event.keyCode {
        case 49: // Space -> Pause / Resume
            currentOverlaySession?.isPaused.toggle()
            return true
        case 36, 76: // Return / Enter -> Complete
            coordinator.completeBreak(exercise: currentRec.exercise)
            return true
        case 124: // Right Arrow -> Another exercise
            coordinator.requestAnotherExercise(currentExerciseID: currentRec.exercise.id)
            return true
        default:
            break
        }

        switch chars {
        case "n":
            coordinator.requestAnotherExercise(currentExerciseID: currentRec.exercise.id)
            return true
        case "s":
            coordinator.snooze(minutes: 5)
            return true
        case "b":
            if let session = currentOverlaySession {
                let next: BreathCadence = session.breathCadence == .resonance446 ? .physiologicalSigh : .resonance446
                session.breathCadence = next
                coordinator.updatePreferences { $0.breathCadence = next }
            }
            return true
        case "v":
            if let session = currentOverlaySession {
                session.voiceCoachEnabled.toggle()
                let enabled = session.voiceCoachEnabled
                coordinator.updatePreferences { $0.voiceCoachEnabled = enabled }
                if !enabled {
                    coordinator.stopOverlayAudio()
                }
            }
            return true
        case "m":
            if let session = currentOverlaySession {
                session.sessionMuted.toggle()
                if session.sessionMuted {
                    coordinator.stopOverlayAudio()
                }
            }
            return true
        case "t":
            if let session = currentOverlaySession {
                session.calmTimerMode.toggle()
                let calm = session.calmTimerMode
                coordinator.updatePreferences { $0.calmTimerMode = calm }
            }
            return true
        case "d":
            if let session = currentOverlaySession {
                session.showDhikr.toggle()
                let show = session.showDhikr
                coordinator.updatePreferences { $0.prayer.showDhikrInStretchOverlay = show }
            }
            return true
        case "z":
            if let session = currentOverlaySession {
                session.currentDhikr = coordinator.prayer.nextOverlayDhikr(after: session.currentDhikr.id)
            }
            return true
        default:
            return false
        }
    }

    private func screenUnderMouseOrMain() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first {
            NSMouseInRect(mouseLocation, $0.frame, false)
        } ?? NSScreen.main ?? NSScreen.screens.first
    }
}
