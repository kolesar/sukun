import AppKit
import SukunCore
import SwiftUI

@main
struct SukunApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var coordinator: AppCoordinator!
    private var windowManager: WindowManager!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        if let uiTestOutputDir = SukunUITestRunner.parseOutputDirectory(arguments: CommandLine.arguments) {
            Task { @MainActor in
                let exitCode = await SukunUITestRunner.run(outputDirectory: uiTestOutputDir)
                exit(exitCode)
            }
            return
        }

        setupMainMenu()

        coordinator = AppCoordinator()
        windowManager = WindowManager(coordinator: coordinator)

        coordinator.isOverlayVisibleCheck = { [weak self] in
            self?.windowManager.isOverlayVisible ?? false
        }
        coordinator.onStatusDisplayUpdate = { [weak self] mode, secondsUntilStretch, prayerStatus in
            self?.windowManager.updateStatusButton(
                mode: mode,
                secondsUntilStretch: secondsUntilStretch,
                prayerStatus: prayerStatus
            )
        }
        coordinator.onShowNudge = { [weak self] kind, rec, reason in
            self?.windowManager.showNudgeHUD(kind: kind, recommendation: rec, reason: reason)
        }
        coordinator.onShowOverlay = { [weak self] rec in
            self?.windowManager.showOverlay(recommendation: rec)
        }
        coordinator.onDismissAllPrompts = { [weak self] in
            self?.windowManager.dismissNudgeHUD()
            self?.windowManager.dismissOverlay()
        }
        coordinator.onShowPrayerAlert = { [weak self] event in
            self?.windowManager.showPrayerHUD(event: event)
        }
        coordinator.onDismissPrayerAlert = { [weak self] in
            self?.windowManager.dismissPrayerHUD()
        }
        coordinator.onOpenUpdateWindow = { [weak self] in
            self?.windowManager.openDashboardWindow(section: .about)
        }

        windowManager.installStatusBarAndPopover()

        NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.windowManager.handleActiveAppResigned()
            }
        }

        coordinator.start()
        Task {
            await coordinator.notificationManager.requestPermissionIfPossible()
        }

        if !coordinator.preferences.hasCompletedOnboarding {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.windowManager.showOnboardingWindow()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator?.stop()
        windowManager?.tearDown()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            windowManager.openDashboardWindow(section: .overview)
        }
        return true
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)

        let appMenu = NSMenu(title: "Sukun")
        appMenuItem.submenu = appMenu

        let settingsItem = NSMenuItem(title: "Settings & Insights…", action: #selector(handleMenuSettings), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)

        let checkUpdatesItem = NSMenuItem(title: "Check for Updates…", action: #selector(handleMenuCheckForUpdates), keyEquivalent: "")
        checkUpdatesItem.target = self
        appMenu.addItem(checkUpdatesItem)

        appMenu.addItem(.separator())

        let closeItem = NSMenuItem(title: "Close Window", action: #selector(handleMenuClose), keyEquivalent: "w")
        closeItem.target = self
        appMenu.addItem(closeItem)

        let quitItem = NSMenuItem(title: "Quit Sukun", action: #selector(handleMenuQuit), keyEquivalent: "q")
        quitItem.target = self
        appMenu.addItem(quitItem)

        NSApp.mainMenu = mainMenu
    }

    @objc private func handleMenuSettings() {
        windowManager.openDashboardWindow(section: .general)
    }

    @objc private func handleMenuCheckForUpdates() {
        windowManager.openDashboardWindow(section: .about)
        Task { @MainActor [weak self] in
            await self?.coordinator.checkForUpdatesNow()
        }
    }

    @objc private func handleMenuClose() {
        windowManager.handleMenuCloseCommand()
    }

    @objc private func handleMenuQuit() {
        NSApp.terminate(nil)
    }
}
