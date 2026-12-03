import AppKit
import Foundation
import SukunCore
import SwiftUI

/// Isolated in-memory persistence store used by `--uitest` so automated verification
/// never reads or mutates the user's real `UserDefaults` or Application Support data.
@MainActor
private final class InMemoryPersistenceStore: ErgonomicPersistence {
    private var preferences: ErgonomicPreferences
    private var stats: DailyErgonomicStats
    private var history: ErgonomicHistory
    private var adaptation: AdaptationProfile

    init(
        preferences: ErgonomicPreferences,
        stats: DailyErgonomicStats,
        history: ErgonomicHistory = ErgonomicHistory(),
        adaptation: AdaptationProfile = AdaptationProfile()
    ) {
        self.preferences = preferences
        self.stats = stats
        self.history = history
        self.adaptation = adaptation
    }

    func loadPreferences() -> ErgonomicPreferences { preferences }
    func savePreferences(_ preferences: ErgonomicPreferences) { self.preferences = preferences }
    func loadStats(for today: Date) -> DailyErgonomicStats { stats }
    func saveStats(_ stats: DailyErgonomicStats) { self.stats = stats }
    func loadHistory() -> ErgonomicHistory { history }
    func saveHistory(_ history: ErgonomicHistory) { self.history = history }
    func loadAdaptation() -> AdaptationProfile { adaptation }
    func saveAdaptation(_ profile: AdaptationProfile) { self.adaptation = profile }
    func clearAdaptation() { adaptation = AdaptationProfile() }
}

/// Headless automated UI and snapshot verification runner launched via `Sukun --uitest [outputDir]`.
///
/// Renders every primary surface (onboarding, menu-bar popover in dark/light, expanded & collapsed
/// stretch/eye-reset/prayer HUDs, full-screen Lottie exercise overlay, dashboard tabs, and
/// multi-language + RTL views) into PNG snapshots, runs structural assertions, writes
/// `uitest-report.txt`, and terminates with exit code 0 (all pass) or 1 (failure).
@MainActor
enum SukunUITestRunner {
    struct CheckResult {
        let name: String
        let passed: Bool
        let detail: String
    }

    static func parseOutputDirectory(arguments: [String]) -> URL? {
        guard let idx = arguments.firstIndex(of: "--uitest") else { return nil }
        if idx + 1 < arguments.count {
            let candidate = arguments[idx + 1]
            if !candidate.hasPrefix("-") {
                return URL(fileURLWithPath: candidate, isDirectory: true)
            }
        }
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("sukun-uitest", isDirectory: true)
    }

    static func run(outputDirectory: URL) async -> Int32 {
        var results: [CheckResult] = []
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        } catch {
            fputs("[SukunUITest] Failed to create output directory: \(error)\n", stderr)
            return 1
        }

        // Build deterministic sample coordinator state without touching real persistence.
        let now = Date()
        var prefs = ErgonomicPreferences()
        prefs.hasCompletedOnboarding = true
        prefs.appLanguage = "en"
        prefs.prayer.isEnabled = true
        prefs.prayer.source = .vaktijaBA
        prefs.prayer.vaktijaLocationName = "Sarajevo"
        prefs.prayer.showDhikrInStretchOverlay = true
        prefs.useOnDeviceCoach = true

        var stats = DailyErgonomicStats(dateKey: DailyErgonomicStats.makeDateKey(for: now))
        stats.activeDeskSecondsToday = 11_700 // 3h 15m
        stats.stretchesCompleted = 5
        stats.eyeResetsCompleted = 6
        stats.breaksSkipped = 1

        let store = InMemoryPersistenceStore(preferences: prefs, stats: stats)
        let coordinator = AppCoordinator(persistence: store)
        coordinator.mode = .working
        coordinator.coachAvailability = .unavailable("Guided Coach")
        coordinator.dailySummary = "Steady morning cadence with 5 posture breaks and 6 eye resets."

        // Seed a realistic prayer status snapshot for Sarajevo Dhuhr window.
        let dhuhrStart = now.addingTimeInterval(-45 * 60)
        let dhuhrEnd = now.addingTimeInterval(135 * 60)
        let asrStart = dhuhrEnd
        let asrEnd = now.addingTimeInterval(260 * 60)

        let dhuhrEntry = ResolvedPrayerEntry(
            prayer: .dhuhr,
            officialStart: dhuhrStart,
            effectiveTime: dhuhrStart,
            windowEnd: dhuhrEnd,
            ruleApplied: .standard,
            wasClampedToValidWindow: false,
            isDaylightSavingTime: false
        )
        let asrEntry = ResolvedPrayerEntry(
            prayer: .asr,
            officialStart: asrStart,
            effectiveTime: asrStart,
            windowEnd: asrEnd,
            ruleApplied: .standard,
            wasClampedToValidWindow: false,
            isDaylightSavingTime: false
        )
        coordinator.prayer.status = PrayerStatusSnapshot(
            currentWindow: dhuhrEntry,
            nextPrayer: asrEntry,
            timeUntilNextPrayer: asrStart.timeIntervalSince(now),
            timeRemainingInCurrentWindow: dhuhrEnd.timeIntervalSince(now),
            currentWindowProgress: dhuhrEntry.windowElapsedProgress(at: now),
            completedPrayersToday: [.fajr],
            locationLabel: "Sarajevo",
            source: .vaktijaBA
        )

        // MARK: 1. Motion Catalog Verification (all 13 Lottie JSON assets)
        let allExercises = ExerciseLibrary.exercises + [ExerciseLibrary.eyeReset]
        var missingMotion: [String] = []
        for ex in allExercises {
            if let asset = MotionAssetCatalog.shared.asset(for: ex.id), !asset.composition.layers.isEmpty {
                continue
            }
            missingMotion.append(ex.id)
        }
        results.append(CheckResult(
            name: "motion-catalog-all-13-lottie-assets",
            passed: missingMotion.isEmpty && allExercises.count == 13,
            detail: missingMotion.isEmpty
                ? "Loaded all \(allExercises.count) Lottie compositions with valid vector layers."
                : "Missing or empty motion assets: \(missingMotion.joined(separator: ", "))"
        ))

        // MARK: 2. In-HUD Exercise Swap Verification
        let initialExercise = ExerciseLibrary.exercises[0]
        var swappedExerciseID: String?
        coordinator.onShowNudge = { _, rec, _ in
            swappedExerciseID = rec.exercise.id
        }
        coordinator.swapHUDExercise(
            currentExerciseID: initialExercise.id,
            kind: .microStretch,
            reason: "UITest swap"
        )
        let swapPassed = swappedExerciseID != nil && swappedExerciseID != initialExercise.id
        results.append(CheckResult(
            name: "hud-swap-exercise",
            passed: swapPassed,
            detail: "Initial=\(initialExercise.id), Swapped=\(swappedExerciseID ?? "nil")"
        ))
        coordinator.onShowNudge = nil

        // MARK: 3. Prayer Ready Menu Bar State Verification
        let prayerReadyActive = coordinator.prayer.status.isPrayerReadyForStatusIcon(preferences: coordinator.preferences.prayer)
        results.append(CheckResult(
            name: "prayer-ready-status-icon",
            passed: prayerReadyActive,
            detail: "isPrayerReadyForStatusIcon=\(prayerReadyActive) for uncompleted active Dhuhr window"
        ))

        // MARK: 4. Surface Renders & Visual Variance Assertions
        let stretchFact = HealthFactLibrary.facts.first ?? HealthFact(
            id: "neck-load",
            category: "Posture",
            text: "Brief posture resets reduce neck and shoulder strain.",
            source: "Ergonomics"
        )
        let eyeFact = HealthFactLibrary.facts.first { $0.id == "eye-2020" } ?? stretchFact

        let stretchRec = BreakRecommendation(
            exercise: ExerciseLibrary.exercises[0],
            fact: stretchFact,
            coachingNote: "You've been in a steady coding stretch — ease neck and shoulder tension.",
            focusCue: "Keep shoulders soft and exhale slowly.",
            generatedByAI: false
        )
        let eyeRec = BreakRecommendation(
            exercise: ExerciseLibrary.eyeReset,
            fact: eyeFact,
            coachingNote: "Soften eye focus 20 feet away for 20 seconds.",
            focusCue: "Blink slowly five times.",
            generatedByAI: false
        )
        let prayerEvent = PrayerNotificationEvent(
            prayer: .dhuhr,
            alertKind: .prayerEntered,
            entry: dhuhrEntry,
            headline: "Time for Dhuhr",
            detail: "Take a calm moment away from the desk.",
            shouldPlaySound: false,
            isQuietMeetingDelivery: false
        )

        // Helper to render & record check
        func capture<V: View>(
            _ name: String,
            size: CGSize,
            dark: Bool = true,
            view: V
        ) {
            let url = outputDirectory.appendingPathComponent("\(name).png")
            let outcome = renderSnapshot(view: view, size: size, dark: dark, to: url)
            results.append(CheckResult(name: "snapshot:\(name)", passed: outcome.passed, detail: outcome.detail))
        }

        // 4a. Onboarding
        capture("01_onboarding", size: CGSize(width: 560, height: 640), dark: true, view:
            OnboardingView(coordinator: coordinator, onFinish: {})
        )

        // 4b. Popover (Dark + Light)
        capture("02_popover_dark", size: SettingsLayout.popoverSize, dark: true, view:
            SettingsView(coordinator: coordinator)
        )
        capture("03_popover_light", size: SettingsLayout.popoverSize, dark: false, view:
            SettingsView(coordinator: coordinator)
        )

        // 4c. Stretch HUD (Expanded & Collapsed 64x64)
        capture("04_stretch_hud_expanded", size: CGSize(width: FloatingNudgeView.expandedWidth, height: 248), dark: true, view:
            FloatingNudgeView(
                kind: .microStretch,
                recommendation: stretchRec,
                reason: "Steady desk work — time for a gentle posture reset.",
                autoEscalateSeconds: 60,
                autoEscalates: true,
                initialCollapsed: false,
                onStartNow: {},
                onDoneEyeReset: {},
                onSnooze: { _ in },
                onSwapExercise: {},
                onSkip: {}
            )
        )
        capture("05_stretch_hud_collapsed", size: CGSize(width: CollapsibleHUDTokens.collapsedDimension, height: CollapsibleHUDTokens.collapsedDimension), dark: true, view:
            FloatingNudgeView(
                kind: .microStretch,
                recommendation: stretchRec,
                reason: "Steady desk work",
                autoEscalateSeconds: 60,
                autoEscalates: true,
                initialCollapsed: true,
                onStartNow: {},
                onDoneEyeReset: {},
                onSnooze: { _ in },
                onSwapExercise: {},
                onSkip: {}
            )
        )

        // 4d. Eye Reset HUD
        capture("06_eye_reset_hud", size: CGSize(width: FloatingNudgeView.expandedWidth, height: 220), dark: true, view:
            FloatingNudgeView(
                kind: .eyeReset2020,
                recommendation: eyeRec,
                reason: "Look 20 feet away for 20 seconds.",
                autoEscalateSeconds: 45,
                autoEscalates: false,
                initialCollapsed: false,
                onStartNow: {},
                onDoneEyeReset: {},
                onSnooze: { _ in },
                onSwapExercise: nil,
                onSkip: {}
            )
        )

        // 4e. Prayer HUD (Expanded with linear progress bar & Collapsed 64x64)
        capture("07_prayer_hud_expanded", size: CGSize(width: PrayerNudgeView.expandedWidth, height: 248), dark: true, view:
            PrayerNudgeView(
                event: prayerEvent,
                timeZone: TimeZone(identifier: "Europe/Sarajevo") ?? .current,
                initialCollapsed: false,
                referenceDate: now,
                onMarkPrayed: {},
                onRemindIn15m: {},
                onDismiss: {}
            )
        )
        capture("08_prayer_hud_collapsed", size: CGSize(width: CollapsibleHUDTokens.collapsedDimension, height: CollapsibleHUDTokens.collapsedDimension), dark: true, view:
            PrayerNudgeView(
                event: prayerEvent,
                timeZone: TimeZone(identifier: "Europe/Sarajevo") ?? .current,
                initialCollapsed: true,
                referenceDate: now,
                onMarkPrayed: {},
                onRemindIn15m: {},
                onDismiss: {}
            )
        )

        // 4f. Full-Screen Lottie Break Overlay with Dhikr
        let overlaySession = OverlaySessionState(
            breathCadence: .resonance446,
            voiceCoachEnabled: false,
            calmTimerMode: false,
            sessionMuted: true,
            showDhikr: true,
            dhikrLanguage: .followApp,
            appLanguageCode: "en",
            currentDhikr: DhikrLibrary.items[0]
        )
        overlaySession.isPaused = true
        capture("09_overlay_lottie", size: CGSize(width: 1120, height: 720), dark: true, view:
            OverlayView(
                recommendation: stretchRec,
                minHoldSeconds: 20,
                animateEntrance: false,
                session: overlaySession,
                onComplete: {},
                onSkip: {},
                onSnooze: { _ in },
                onNext: {}
            )
        )
        capture("09b_lottie_canvas_chin_tucks", size: CGSize(width: 320, height: 240), dark: true, view:
            ExerciseAnimationView(
                exerciseID: "chin-tucks",
                bodyRegion: .neck,
                activeSide: .neutral,
                isPaused: true,
                breathOpenness: 0.55
            )
        )
        capture("09c_lottie_canvas_eye_reset", size: CGSize(width: 320, height: 240), dark: true, view:
            ExerciseAnimationView(
                exerciseID: "eye-20-20-20",
                bodyRegion: .eyes,
                activeSide: .neutral,
                isPaused: true,
                breathOpenness: 0.55
            )
        )

        // 4g. Dashboard Sections (Overview, Exercises, Smart & Audio with Local AI Coach, Prayer, About)
        let router = DashboardRouter()
        let dashboardSections: [(String, DashboardSection)] = [
            ("10_dashboard_overview", .overview),
            ("11_dashboard_exercises", .exercises),
            ("12_dashboard_smart_audio", .smartAudio),
            ("13_dashboard_prayer", .prayer),
            ("14_dashboard_about", .about)
        ]
        for (fileName, section) in dashboardSections {
            router.selectedSection = section
            capture(fileName, size: CGSize(width: 960, height: 680), dark: true, view:
                SukunDashboardView(coordinator: coordinator, router: router)
            )
        }

        // MARK: 5. Multi-Language & RTL Verification (bs, de, ar RTL, ur RTL)
        let originalLang = coordinator.preferences.appLanguage
        let languageChecks: [(code: String, expectRTL: Bool, fileName: String)] = [
            ("bs", false, "15_popover_bs"),
            ("de", false, "16_popover_de"),
            ("ar", true, "17_popover_ar_rtl"),
            ("ur", true, "18_popover_ur_rtl")
        ]
        for check in languageChecks {
            coordinator.localization.apply(languagePreference: check.code)
            let isRTL = coordinator.localization.layoutDirection == .rightToLeft
            results.append(CheckResult(
                name: "locale-direction:\(check.code)",
                passed: isRTL == check.expectRTL,
                detail: "code=\(check.code), isRTL=\(isRTL), expectedRTL=\(check.expectRTL)"
            ))
            if check.code == "bs" {
                let dhuhrBs = Loc.t("prayer.dhuhr")
                let fajrBs = Loc.t("prayer.fajr")
                let bosnianOK = dhuhrBs == "Podne" && fajrBs == "Zora"
                results.append(CheckResult(
                    name: "locale-bosnian-takvim-names",
                    passed: bosnianOK,
                    detail: "fajr=\(fajrBs), dhuhr=\(dhuhrBs)"
                ))
            }
            capture(check.fileName, size: SettingsLayout.popoverSize, dark: true, view:
                SettingsView(coordinator: coordinator)
            )
        }
        coordinator.localization.apply(languagePreference: originalLang)

        // MARK: 6. Write Summary Report
        let passCount = results.filter(\.passed).count
        let failCount = results.count - passCount
        var lines: [String] = [
            "Sukun macOS Automated UI Verification Report",
            "Output Directory: \(outputDirectory.path)",
            "Passed: \(passCount)/\(results.count)  Failed: \(failCount)",
            String(repeating: "-", count: 72)
        ]
        for result in results {
            let badge = result.passed ? "PASS" : "FAIL"
            lines.append("[\(badge)] \(result.name) — \(result.detail)")
        }
        let reportText = lines.joined(separator: "\n") + "\n"
        let reportURL = outputDirectory.appendingPathComponent("uitest-report.txt")
        try? reportText.write(to: reportURL, atomically: true, encoding: .utf8)
        fputs(reportText, stdout)

        return failCount == 0 ? 0 : 1
    }

    // MARK: - Offscreen AppKit / SwiftUI Snapshot Renderer

    private static func renderSnapshot<V: View>(
        view: V,
        size: CGSize,
        dark: Bool,
        to url: URL
    ) -> (passed: Bool, detail: String) {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let colorScheme: ColorScheme = dark ? .dark : .light

        let wrapped = view
            .frame(width: size.width, height: size.height)
            .background(Color(nsColor: .windowBackgroundColor))
            .preferredColorScheme(colorScheme)

        let hostingView = NSHostingView(rootView: wrapped)
        hostingView.frame = NSRect(origin: .zero, size: size)
        hostingView.appearance = appearance

        let window = NSWindow(
            contentRect: NSRect(x: -10_000, y: -10_000, width: size.width, height: size.height),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = appearance
        window.backgroundColor = .windowBackgroundColor
        window.isOpaque = true
        window.contentView = hostingView
        window.orderBack(nil)

        // Flush layout and Core Animation commit.
        hostingView.layoutSubtreeIfNeeded()
        hostingView.displayIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        hostingView.layoutSubtreeIfNeeded()

        defer {
            window.orderOut(nil)
            window.contentView = nil
        }

        guard let rep = hostingView.bitmapImageRepForCachingDisplay(in: hostingView.bounds) else {
            return (false, "Failed to allocate NSBitmapImageRep")
        }
        hostingView.cacheDisplay(in: hostingView.bounds, to: rep)

        var finalRep = rep
        var variance = estimatePixelVariance(in: finalRep)

        // Fallback to SwiftUI ImageRenderer for TimelineView / Canvas views whose Metal layer
        // does not flush synchronously into AppKit's offscreen cacheDisplay bitmap.
        if variance <= 1.0 {
            let renderer = ImageRenderer(content: wrapped)
            renderer.scale = 2.0
            if let cgImage = renderer.cgImage {
                let swiftUIRep = NSBitmapImageRep(cgImage: cgImage)
                let swiftUIVariance = estimatePixelVariance(in: swiftUIRep)
                if swiftUIVariance > variance {
                    finalRep = swiftUIRep
                    variance = swiftUIVariance
                }
            }
        }

        guard let pngData = finalRep.representation(using: .png, properties: [:]) else {
            return (false, "Failed to encode PNG data")
        }

        do {
            try pngData.write(to: url, options: .atomic)
        } catch {
            return (false, "Failed to write PNG: \(error.localizedDescription)")
        }

        let ok = pngData.count > 1024 && variance > 1.0
        return (
            ok,
            "\(finalRep.pixelsWide)x\(finalRep.pixelsHigh)px, \(pngData.count) bytes, variance=\(String(format: "%.1f", variance))"
        )
    }

    /// Samples a grid of pixels across the rendered bitmap to confirm real UI content was drawn
    /// rather than a flat/blank/transparent frame.
    private static func estimatePixelVariance(in rep: NSBitmapImageRep) -> Double {
        let w = rep.pixelsWide
        let h = rep.pixelsHigh
        guard w > 0, h > 0 else { return 0 }

        let stepX = max(1, w / 24)
        let stepY = max(1, h / 24)
        var luminances: [Double] = []
        luminances.reserveCapacity(600)

        var y = 0
        while y < h {
            var x = 0
            while x < w {
                if let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) {
                    let lum = (0.299 * Double(color.redComponent)
                        + 0.587 * Double(color.greenComponent)
                        + 0.114 * Double(color.blueComponent)) * 255.0
                    luminances.append(lum)
                }
                x += stepX
            }
            y += stepY
        }

        guard !luminances.isEmpty else { return 0 }
        let mean = luminances.reduce(0, +) / Double(luminances.count)
        let sumSq = luminances.reduce(0) { acc, value in
            let diff = value - mean
            return acc + diff * diff
        }
        return (sumSq / Double(luminances.count)).squareRoot()
    }
}
