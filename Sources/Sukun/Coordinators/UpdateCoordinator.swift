import AppKit
import Foundation
import Observation
import SukunCore

/// Dedicated coordinator managing GitHub Releases update discovery, calm context-aware user notifications,
/// cryptographic verification, atomic in-place `.app` installation, and relaunch.
@Observable
@MainActor
final class UpdateCoordinator {
    var state: UpdateState = .idle
    var availableUpdate: AvailableUpdate?
    var lastCheckedDate: Date?
    var installCapability: UpdateInstallCapability

    /// Installed marketing version & build read from `Bundle.main`.
    let currentVersion: AppVersion
    let currentBuild: Int?

    /// True while a non-skipped update is available and ready to surface in the menu-bar popover / sidebar.
    var hasVisibleUpdate: Bool {
        availableUpdate != nil && !isBannerDismissedForSession
    }

    var isBusy: Bool {
        switch state {
        case .checking, .downloading, .verifying, .installing:
            return true
        default:
            return false
        }
    }

    var releasesPageURL: URL {
        service.configuration.releasesPageURL
    }

    private let service: AppUpdateService
    private var isBannerDismissedForSession: Bool = false
    private var notifiedVersionIDs: Set<String> = []
    private var pendingNotificationUpdate: AvailableUpdate?
    private var backgroundCheckTask: Task<Void, Never>?

    var onLastCheckTimestampChanged: ((Double) -> Void)?
    var onSkipVersionRequested: ((String) -> Void)?
    var onPostSystemNotification: ((AvailableUpdate) -> Void)?
    var onClearSystemNotification: (() -> Void)?

    /// Automatic background check interval (24 hours).
    private static let automaticCheckInterval: TimeInterval = 24 * 60 * 60

    init(service: AppUpdateService = AppUpdateService()) {
        self.service = service
        let installed = AppUpdateService.currentInstalledVersion()
        self.currentVersion = installed.version
        self.currentBuild = installed.build
        self.installCapability = AppUpdateService.evaluateInstallCapability()
    }

    // MARK: - Lifecycle & Background Scheduling

    func startBackgroundChecksIfEnabled(preferences: ErgonomicPreferences) {
        backgroundCheckTask?.cancel()
        if preferences.lastUpdateCheckTimestamp > 0 {
            lastCheckedDate = Date(timeIntervalSince1970: preferences.lastUpdateCheckTimestamp)
        }
        guard preferences.autoCheckForUpdates else { return }

        backgroundCheckTask = Task { [weak self] in
            // Gentle startup delay so Sukun never slows down login or steals attention at launch.
            try? await Task.sleep(for: .seconds(45))
            while !Task.isCancelled {
                guard let self else { return }
                let now = Date()
                let lastCheck = self.lastCheckedDate ?? .distantPast
                if now.timeIntervalSince(lastCheck) >= Self.automaticCheckInterval {
                    await self.checkForUpdates(userInitiated: false, skippedVersion: preferences.skippedUpdateVersion)
                }
                // Wake hourly to see if 24h has elapsed (resilient across Mac sleep/wake).
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }

    func stop() {
        backgroundCheckTask?.cancel()
        backgroundCheckTask = nil
    }

    func handleAutoCheckPreferenceChanged(_ enabled: Bool, preferences: ErgonomicPreferences) {
        if enabled {
            startBackgroundChecksIfEnabled(preferences: preferences)
        } else {
            stop()
        }
    }

    // MARK: - Update Checking

    func checkForUpdates(userInitiated: Bool, skippedVersion: String) async {
        guard !isBusy else { return }
        installCapability = AppUpdateService.evaluateInstallCapability()
        state = .checking

        do {
            let outcome = try await service.checkForUpdate(
                currentVersion: currentVersion,
                currentBuild: currentBuild
            )
            let now = Date()
            lastCheckedDate = now
            onLastCheckTimestampChanged?(now.timeIntervalSince1970)

            switch outcome {
            case .upToDate:
                availableUpdate = nil
                pendingNotificationUpdate = nil
                state = .upToDate(checkedAt: now)
                onClearSystemNotification?()

            case .updateAvailable(let update):
                let isSkipped = !userInitiated
                    && !skippedVersion.isEmpty
                    && skippedVersion == update.version.description
                if isSkipped {
                    availableUpdate = nil
                    state = .upToDate(checkedAt: now)
                    return
                }

                availableUpdate = update
                isBannerDismissedForSession = false
                state = .available(update)

                if !userInitiated && !notifiedVersionIDs.contains(update.id) {
                    // Queue system notification so AppCoordinator delivers it at a calm moment
                    // (never during calls, Focus mode, full-screen presentations, or active breaks).
                    pendingNotificationUpdate = update
                }
            }
        } catch {
            if userInitiated {
                state = .failed(error.localizedDescription)
            } else {
                // Silent failure on background checks to avoid noisy errors when offline.
                if let existing = availableUpdate {
                    state = .available(existing)
                } else {
                    state = .idle
                }
            }
        }
    }

    /// Called by `AppCoordinator` during its calm tick loop; posts the queued macOS notification
    /// only when the user is not in a call, presentation, Focus mode, or break overlay.
    func deliverPendingNotificationIfCalm(isQuietContext: Bool) {
        guard isQuietContext, let update = pendingNotificationUpdate else { return }
        pendingNotificationUpdate = nil
        guard !notifiedVersionIDs.contains(update.id) else { return }
        notifiedVersionIDs.insert(update.id)
        onPostSystemNotification?(update)
    }

    // MARK: - User Actions (Skip / Dismiss / Download & Install / Relaunch)

    func dismissBannerForSession() {
        isBannerDismissedForSession = true
        onClearSystemNotification?()
    }

    func skipAvailableUpdate() {
        guard let update = availableUpdate else { return }
        let versionString = update.version.description
        availableUpdate = nil
        pendingNotificationUpdate = nil
        isBannerDismissedForSession = true
        state = .upToDate(checkedAt: lastCheckedDate ?? Date())
        onClearSystemNotification?()
        onSkipVersionRequested?(versionString)
    }

    func skipVersion(versionString: String) {
        if availableUpdate?.version.description == versionString {
            availableUpdate = nil
            pendingNotificationUpdate = nil
            isBannerDismissedForSession = true
            state = .upToDate(checkedAt: lastCheckedDate ?? Date())
        }
        onClearSystemNotification?()
        onSkipVersionRequested?(versionString)
    }

    func openReleasePage() {
        let url = availableUpdate?.releaseURL ?? service.configuration.releasesPageURL
        NSWorkspace.shared.open(url)
    }

    /// Downloads, cryptographically verifies, extracts with `ditto`, validates signature & bundle ID,
    /// and atomically replaces the installed `.app` bundle. Transitions to `.readyToRelaunch` so the user
    /// stays in full control of when the app restarts (or relaunches immediately if requested).
    func downloadAndInstallAvailableUpdate(autoRelaunch: Bool = false) async {
        guard let update = availableUpdate, !isBusy else { return }
        installCapability = AppUpdateService.evaluateInstallCapability()
        guard installCapability.canInstallInPlace else {
            openReleasePage()
            return
        }

        state = .downloading(update, progress: 0)
        onClearSystemNotification?()

        do {
            try await service.downloadAndInstall(
                update: update,
                currentVersion: currentVersion,
                onProgress: { [weak self] progress in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        if case .downloading(let current, _) = self.state {
                            self.state = .downloading(current, progress: progress)
                        }
                    }
                },
                onStageChange: { [weak self] stage in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        switch stage {
                        case .downloading:
                            self.state = .downloading(update, progress: 0)
                        case .verifying:
                            self.state = .verifying(update)
                        case .installing:
                            self.state = .installing(update)
                        }
                    }
                }
            )
            state = .readyToRelaunch(update)
            if autoRelaunch {
                relaunchUpdatedApp()
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func relaunchUpdatedApp() {
        do {
            try service.scheduleRelaunch()
            NSApp.terminate(nil)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}
