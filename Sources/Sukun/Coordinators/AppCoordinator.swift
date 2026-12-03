import AppKit
import Foundation
import Observation
import ServiceManagement
import SukunCore

/// Slim top-level orchestrator composing `ContextEngine`, `PrayerCoordinator`, `IntegrationCoordinator`,
/// `BreakCoachService`, `SoundCueService`, `LocalizationController`, `GlobalHotKeyService`,
/// and `ErgonomicPersistence` (SRP + DIP).
@Observable
@MainActor
final class AppCoordinator {
    var preferences: ErgonomicPreferences
    var mode: ActivityMode = .offDuty(.waitingForFirstActivity)
    var stats: DailyErgonomicStats
    var history: ErgonomicHistory
    var latestSnapshot: SignalSnapshot = SignalSnapshot()
    var dailySummary: String?
    var currentWorkContext: WorkContextSnapshot = WorkContextSnapshot(category: .other, appName: nil, bundleID: nil)
    var adaptationInsight: String?
    var learnedProfile: AdaptationProfile = AdaptationProfile()
    var workRhythm7d: WorkRhythmSummary = .empty
    var currentAdaptiveGuidance: AdaptiveBreakGuidance = AdaptiveBreakGuidance()
    var coachChatReply: String?
    var coachMessages: [CoachChatMessage] = []
    var isAskingCoach: Bool = false
    var isDetectingLocalAI: Bool = false
    var coachAvailability: CoachAvailabilityState = .unavailable("Checking...")
    var launchAtLoginEnabled: Bool = false

    let localization: LocalizationController
    let prayer: PrayerCoordinator
    let integrations: IntegrationCoordinator
    let notificationManager: NotificationManager
    let updates: UpdateCoordinator

    private let persistence: any ErgonomicPersistence
    private let engine: ContextEngine
    private let hidProbe: HIDActivityProbe
    private let coachService: BreakCoachService
    private let soundService: SoundCueService
    private let hotKeyService: GlobalHotKeyService

    private var manualPauseUntil: Date?
    private var prewarmedRecommendation: BreakRecommendation?
    private var isPrewarmingCoach: Bool = false
    private var sessionShownExerciseIDs: Set<String> = []
    private var currentActiveExercise: Exercise?
    private var lastAppSwitchDate: Date?
    private var appActivationObserver: NSObjectProtocol?

    private var contextLoopTask: Task<Void, Never>?
    private var integrationLoopTask: Task<Void, Never>?

    var isOverlayVisibleCheck: (() -> Bool)?
    var onStatusDisplayUpdate: ((ActivityMode, TimeInterval, PrayerStatusSnapshot) -> Void)?
    var onShowNudge: ((BreakKind, BreakRecommendation, String) -> Void)?
    var onShowOverlay: ((BreakRecommendation) -> Void)?
    var onDismissAllPrompts: (() -> Void)?
    var onShowPrayerAlert: ((PrayerNotificationEvent) -> Void)?
    var onDismissPrayerAlert: (() -> Void)?
    var onOpenSettingsWindow: (() -> Void)?
    var onOpenInsightsWindow: (() -> Void)?
    var onOpenUpdateWindow: (() -> Void)?

    var isManuallyPaused: Bool {
        if let manualPauseUntil { return Date() < manualPauseUntil }
        return false
    }

    var secondsUntilNextStretch: TimeInterval {
        engine.secondsUntilNextStretch
    }

    var isSoundSuppressed: Bool {
        latestSnapshot.isMicrophoneActive || latestSnapshot.isCameraActive || latestSnapshot.isFocusModeActive
    }

    init(
        persistence: any ErgonomicPersistence = UserDefaultsPersistenceStore(),
        prayer: PrayerCoordinator = PrayerCoordinator(),
        integrations: IntegrationCoordinator = IntegrationCoordinator(),
        hidProbe: HIDActivityProbe = HIDActivityProbe(),
        coachService: BreakCoachService = BreakCoachService(),
        soundService: SoundCueService = SoundCueService(),
        notificationManager: NotificationManager = NotificationManager(),
        hotKeyService: GlobalHotKeyService = GlobalHotKeyService(),
        updates: UpdateCoordinator = UpdateCoordinator()
    ) {
        let now = Date()
        var loadedPrefs = persistence.loadPreferences()
        let repairedPrayer = loadedPrefs.prayer.repairedVaktijaSelection()
        if repairedPrayer != loadedPrefs.prayer {
            loadedPrefs.prayer = repairedPrayer
            persistence.savePreferences(loadedPrefs)
        }
        let loadedStats = persistence.loadStats(for: now)
        let loadedHistory = persistence.loadHistory()
        let loadedAdaptation = persistence.loadAdaptation()

        self.persistence = persistence
        self.localization = LocalizationController(
            languagePreference: loadedPrefs.appLanguage,
            theme: loadedPrefs.appTheme
        )
        self.prayer = prayer
        self.integrations = integrations
        self.hidProbe = hidProbe
        self.coachService = coachService
        self.soundService = soundService
        self.notificationManager = notificationManager
        self.hotKeyService = hotKeyService
        self.updates = updates

        self.preferences = loadedPrefs
        self.stats = loadedStats
        self.history = loadedHistory
        self.learnedProfile = loadedAdaptation
        self.engine = ContextEngine(
            preferences: loadedPrefs,
            stats: loadedStats,
            adaptationProfile: loadedAdaptation
        )
        self.adaptationInsight = loadedPrefs.adaptToBehavior ? loadedAdaptation.insightSummary() : nil

        // Restore persisted completed prayers for today's date in the configured prayer timezone.
        var prayerCal = Calendar(identifier: .gregorian)
        prayerCal.timeZone = loadedPrefs.prayer.effectiveTimeZone
        let prayerTodayKey = DailyErgonomicStats.makeDateKey(for: now, calendar: prayerCal)
        let savedPrayers = loadedHistory.completedPrayers(forDateKey: prayerTodayKey)
        if !savedPrayers.isEmpty {
            prayer.restoreCompletedPrayers(savedPrayers, forDateKey: prayerTodayKey)
        }

        // Persist finalized previous day stats cleanly on midnight rollover.
        self.engine.onDayRollover = { [weak self] finalizedDay in
            guard let self else { return }
            self.history.upsert(stats: finalizedDay)
            self.persistence.saveHistory(self.history)
        }

        // Persist prayer completions immediately whenever marked or toggled.
        self.prayer.onCompletedPrayersChanged = { [weak self] dateKey, completedSet in
            guard let self else { return }
            self.history.updateCompletedPrayers(completedSet, forDateKey: dateKey)
            self.persistence.saveHistory(self.history)
        }

        // Wire software update persistence & calm notification delivery.
        self.updates.onLastCheckTimestampChanged = { [weak self] timestamp in
            guard let self else { return }
            self.preferences.lastUpdateCheckTimestamp = timestamp
            self.persistence.savePreferences(self.preferences)
        }
        self.updates.onSkipVersionRequested = { [weak self] versionString in
            guard let self else { return }
            self.preferences.skippedUpdateVersion = versionString
            self.persistence.savePreferences(self.preferences)
        }
        self.updates.onPostSystemNotification = { [weak self] update in
            self?.notificationManager.postUpdateAvailableNotification(update: update)
        }
        self.updates.onClearSystemNotification = { [weak self] in
            self?.notificationManager.clearUpdateNotifications()
        }

        refreshSystemFlags()
    }

    // MARK: - Lifecycle

    func start() {
        localization.apply(languagePreference: preferences.appLanguage)
        localization.apply(theme: preferences.appTheme)
        refreshSystemFlags()
        coachAvailability = coachService.availabilityState()
        integrations.restoreSavedSessions()

        configureNotificationsAndIntents()
        configureGlobalHotKey()
        observeAppSwitches()

        contextLoopTask?.cancel()
        contextLoopTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.performTick(isOverlayVisible: self?.isOverlayVisibleCheck?() ?? false)
                try? await Task.sleep(for: .seconds(2))
            }
        }

        integrationLoopTask?.cancel()
        integrationLoopTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.integrations.refreshNow(preferences: self.preferences, coachService: self.coachService)
                self.syncCalendarDigestToEngine()
                await self.prayer.refreshScheduleIfNeeded(preferences: self.preferences.prayer)
                try? await Task.sleep(for: .seconds(30))
            }
        }

        refreshWorkRhythm()

        Task { [weak self] in
            guard let self else { return }
            await self.prayer.loadVaktijaLocationsIfNeeded()
            await self.prayer.loadVaktijaEULocationsIfNeeded()
            await self.prayer.refreshScheduleNow(preferences: self.preferences.prayer)
            if let key = self.prayer.todaySchedule?.dateKey {
                let saved = self.history.completedPrayers(forDateKey: key)
                if !saved.isEmpty {
                    self.prayer.restoreCompletedPrayers(saved, forDateKey: key)
                }
            }
        }

        coachService.prewarmSessionIfNeeded()
        prewarmCoachRecommendation()
        Task { [weak self] in
            await self?.refreshCoachAvailability(forceRefresh: false)
        }
        updates.startBackgroundChecksIfEnabled(preferences: preferences)
    }

    func stop() {
        contextLoopTask?.cancel()
        integrationLoopTask?.cancel()
        updates.stop()
        hotKeyService.unregister()
        if let token = appActivationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(token)
            appActivationObserver = nil
        }
        persistCurrentProgress()
    }

    // MARK: - Preferences & System Settings

    func updatePreferences(_ mutate: (inout ErgonomicPreferences) -> Void) {
        let oldNote = preferences.userErgonomicNote
        let oldPrayer = preferences.prayer
        let oldLanguage = preferences.appLanguage
        let oldTheme = preferences.appTheme
        let oldShortcut = preferences.globalShortcutEnabled
        let oldAutoCheckUpdates = preferences.autoCheckForUpdates
        let oldCoachConfig = preferences.localAICoachConfig

        mutate(&preferences)
        engine.preferences = preferences
        persistence.savePreferences(preferences)
        refreshSystemFlags()

        if oldLanguage != preferences.appLanguage {
            localization.apply(languagePreference: preferences.appLanguage)
        }
        if oldTheme != preferences.appTheme {
            localization.apply(theme: preferences.appTheme)
        }
        if oldShortcut != preferences.globalShortcutEnabled {
            configureGlobalHotKey()
        }
        if oldAutoCheckUpdates != preferences.autoCheckForUpdates {
            updates.handleAutoCheckPreferenceChanged(preferences.autoCheckForUpdates, preferences: preferences)
        }

        prayer.handlePreferencesChanged(old: oldPrayer, new: preferences.prayer)
        syncEngineState()

        if oldCoachConfig != preferences.localAICoachConfig {
            Task { [weak self] in
                await self?.refreshCoachAvailability(forceRefresh: false)
            }
        }

        if oldNote != preferences.userErgonomicNote || !preferences.useOnDeviceCoach || oldCoachConfig != preferences.localAICoachConfig {
            prewarmedRecommendation = nil
            prewarmCoachRecommendation()
        }
    }

    func resetLearnedHabits() {
        engine.adaptationProfile = AdaptationProfile()
        persistence.clearAdaptation()
        adaptationInsight = nil
        prewarmedRecommendation = nil
        prewarmCoachRecommendation()
        syncEngineState()
    }

    func resetTodayStats() {
        engine.resetTodayStats(now: Date())
        stats = engine.stats
        persistence.saveStats(stats)
        syncEngineState()
    }

    func deleteAllHistory() {
        history = ErgonomicHistory()
        persistence.saveHistory(history)
        resetLearnedHabits()
        resetTodayStats()
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Preserve current OS registration status below
        }
        launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)
    }

    func refreshSystemFlags() {
        launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)
        integrations.refreshSystemFlags(preferences: preferences)
    }

    // MARK: - Global Hotkey (⌃⌥B)

    private func configureGlobalHotKey() {
        hotKeyService.configure(enabled: preferences.globalShortcutEnabled) { [weak self] in
            self?.handleGlobalHotKeyTriggered()
        }
    }

    func handleGlobalHotKeyTriggered() {
        if isOverlayVisibleCheck?() == true {
            skipPendingBreak(kind: currentActiveExercise?.breakKind ?? .microStretch)
        } else {
            triggerStretchNow()
        }
    }

    // MARK: - Break Actions

    func pauseFor(minutes: Int) {
        manualPauseUntil = Date().addingTimeInterval(TimeInterval(minutes * 60))
        onDismissAllPrompts?()
        performTick(isOverlayVisible: false)
    }

    func clearManualPause() {
        manualPauseUntil = nil
        performTick(isOverlayVisible: false)
    }

    func snooze(minutes: Int) {
        sessionShownExerciseIDs.removeAll()
        currentActiveExercise = nil
        engine.snooze(minutes: minutes)
        onDismissAllPrompts?()
        notificationManager.clearPendingNotifications()
        syncEngineState()
        persistence.saveAdaptation(engine.adaptationProfile)
    }

    func resetTimers() {
        manualPauseUntil = nil
        sessionShownExerciseIDs.removeAll()
        currentActiveExercise = nil
        engine.resetTimers()
        onDismissAllPrompts?()
        syncEngineState()
    }

    func triggerStretchNow() {
        let kind: BreakKind = Int(engine.stats.continuousSittingSeconds / 60) >= 90 ? .walkingBreak : .microStretch
        let rec: BreakRecommendation
        if let cached = usablePrewarmedRecommendation(for: kind, insight: integrations.scheduleInsight) {
            rec = cached
            prewarmedRecommendation = nil
        } else {
            rec = coachService.instantRecommendation(context: makeCoachContext(kind: kind, reason: "Manual stretch session"))
        }
        presentFullScreenOverlay(rec: rec, startEngineBreakKind: kind)
        prewarmCoachRecommendation()
    }

    func triggerStretch(for region: BodyRegion) {
        if region == .eyes {
            triggerEyeResetNow()
            return
        }
        let preferred = ExerciseLibrary.selectExercise(
            for: .microStretch,
            recentIDs: [],
            recentRegions: [],
            continuousSittingMinutes: 30,
            preferredRegions: [region]
        )
        triggerExerciseNow(preferred, focusCueOverride: "\(ContentText.bodyRegion(region)) focus")
    }

    func triggerExerciseNow(_ exercise: Exercise, focusCueOverride: String? = nil) {
        let rec = BreakRecommendation(
            exercise: exercise,
            fact: HealthFactLibrary.fact(for: exercise.bodyRegion),
            coachingNote: ContentText.exerciseInstructions(exercise),
            focusCue: focusCueOverride ?? ContentText.exerciseSafety(exercise),
            generatedByAI: false
        )
        presentFullScreenOverlay(rec: rec, startEngineBreakKind: exercise.breakKind)
    }

    func startRecommendedBreak(_ recommendation: BreakRecommendation) {
        presentFullScreenOverlay(rec: recommendation, startEngineBreakKind: recommendation.exercise.breakKind)
        prewarmCoachRecommendation()
    }

    func previewBreakNudge() {
        let kind: BreakKind = .microStretch
        let rec = coachService.instantRecommendation(
            context: makeCoachContext(kind: kind, reason: "Preview · 30 min of desk work")
        )
        currentActiveExercise = rec.exercise
        soundService.play(.nudge, preferences: preferences, isSuppressedByContext: false)
        onShowNudge?(kind, rec, "Preview · 30 min of desk work")
    }

    func triggerEyeResetNow() {
        let rec = coachService.instantRecommendation(context: makeCoachContext(kind: .eyeReset2020, reason: "20-20-20 visual eye reset"))
        soundService.play(.eyeReset, preferences: preferences, isSuppressedByContext: isSoundSuppressed)
        onShowNudge?(.eyeReset2020, rec, ContentText.breakKind(.eyeReset2020))
    }

    func completeBreak(exercise: Exercise) {
        soundService.stopSpeaking()
        sessionShownExerciseIDs.removeAll()
        currentActiveExercise = nil
        engine.markBreakCompleted(exercise: exercise)
        soundService.play(.stretchComplete, preferences: preferences, isSuppressedByContext: isSoundSuppressed)
        onDismissAllPrompts?()
        notificationManager.clearPendingNotifications()
        syncEngineState()
        persistCurrentProgress()
        prewarmedRecommendation = nil
        prewarmCoachRecommendation()
    }

    func refreshDailyReflection() async {
        history.upsert(stats: engine.stats, completedPrayers: prayer.status.completedPrayersToday)
        dailySummary = await coachService.summarizeDay(
            stats: engine.stats,
            adaptation: engine.adaptationProfile,
            history: history,
            useAI: preferences.useOnDeviceCoach,
            localAIConfig: preferences.localAICoachConfig
        )
    }

    func refreshCoachAvailability(forceRefresh: Bool = false) async {
        coachAvailability = await coachService.resolvedAvailability(
            config: preferences.localAICoachConfig,
            forceRefresh: forceRefresh
        )
    }

    func detectLocalAICoach() async {
        isDetectingLocalAI = true
        defer { isDetectingLocalAI = false }
        let probeConfig = LocalAICoachConfig(
            mode: preferences.localAICoachMode == .guidedOnly ? .localOpenAIOnly : preferences.localAICoachMode,
            customEndpointURL: preferences.localAIEndpointURL,
            preferredModel: preferences.localAIModelName
        )
        _ = await coachService.detectLocalAI(config: probeConfig)
        coachAvailability = await coachService.resolvedAvailability(
            config: preferences.localAICoachConfig,
            forceRefresh: false
        )
    }

    func skipPendingBreak(kind: BreakKind) {
        soundService.stopSpeaking()
        sessionShownExerciseIDs.removeAll()
        let skippedExercise = currentActiveExercise
        currentActiveExercise = nil
        engine.markBreakSkipped(kind: kind, exercise: skippedExercise)
        onDismissAllPrompts?()
        notificationManager.clearPendingNotifications()
        syncEngineState()
        persistCurrentProgress()
    }

    func requestAnotherExercise(currentExerciseID: String) {
        soundService.stopSpeaking()
        if let current = ExerciseLibrary.exercise(withID: currentExerciseID) {
            engine.recordExerciseSwapped(exercise: current)
            persistence.saveAdaptation(engine.adaptationProfile)
        }
        sessionShownExerciseIDs.insert(currentExerciseID)
        let rec = coachService.alternativeRecommendation(
            after: currentExerciseID,
            excludingIDs: sessionShownExerciseIDs,
            reason: "Alternative movement"
        )
        currentActiveExercise = rec.exercise
        if sessionShownExerciseIDs.contains(rec.exercise.id) {
            sessionShownExerciseIDs = [currentExerciseID, rec.exercise.id]
        } else {
            sessionShownExerciseIDs.insert(rec.exercise.id)
        }
        onShowOverlay?(rec)
        syncEngineState()
    }

    /// Swaps the recommended exercise directly inside the visible floating stretch HUD
    /// without opening the full-screen overlay, preserving the user's swap preference in adaptation.
    func swapHUDExercise(currentExerciseID: String, kind: BreakKind, reason: String) {
        guard kind != .eyeReset2020 else { return }
        if let current = ExerciseLibrary.exercise(withID: currentExerciseID) {
            engine.recordExerciseSwapped(exercise: current)
            persistence.saveAdaptation(engine.adaptationProfile)
        }
        sessionShownExerciseIDs.insert(currentExerciseID)
        let preferSeated = integrations.scheduleInsight.shouldPreferShortSeatedBreak
        let altExercise = ExerciseLibrary.selectAlternativeExercise(
            after: currentExerciseID,
            excludingIDs: sessionShownExerciseIDs,
            preferSeated: preferSeated
        )
        let rec = BreakRecommendation(
            exercise: altExercise,
            fact: HealthFactLibrary.fact(for: altExercise.bodyRegion),
            coachingNote: ContentText.exerciseInstructions(altExercise),
            focusCue: ContentText.exerciseSafety(altExercise),
            generatedByAI: false
        )
        currentActiveExercise = rec.exercise
        if sessionShownExerciseIDs.contains(rec.exercise.id) {
            sessionShownExerciseIDs = [currentExerciseID, rec.exercise.id]
        } else {
            sessionShownExerciseIDs.insert(rec.exercise.id)
        }
        onShowNudge?(kind, rec, reason)
        syncEngineState()
    }

    // MARK: - Audio Cues

    func playPhaseCue(_ phase: ExercisePhase, isInitial: Bool, sessionMuted: Bool) {
        if !isInitial {
            soundService.play(.phaseSwitch, preferences: preferences, isSuppressedByContext: isSoundSuppressed, sessionMuted: sessionMuted)
        }
        if let speech = phase.speechCue {
            soundService.speakCue(speech, preferences: preferences, isSuppressedByContext: isSoundSuppressed, sessionMuted: sessionMuted)
        }
    }

    func playCompletionReadyCue(sessionMuted: Bool) {
        soundService.play(.phaseSwitch, preferences: preferences, isSuppressedByContext: isSoundSuppressed, sessionMuted: sessionMuted)
        soundService.speakCue(
            "Stretch complete. Return whenever you're ready.",
            preferences: preferences,
            isSuppressedByContext: isSoundSuppressed,
            sessionMuted: sessionMuted
        )
    }

    func stopOverlayAudio() {
        soundService.stopSpeaking()
    }

    func playTestChime() {
        soundService.play(.nudge, preferences: preferences, isSuppressedByContext: false)
    }

    // MARK: - Coach Interaction (Multi-Turn Streaming, On-Device Apple FoundationModels)

    func resetCoachChat() {
        coachMessages.removeAll()
        coachChatReply = nil
        coachService.resetCoachConversation()
    }

    func askCoach(_ question: String) async {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isAskingCoach = true
        defer { isAskingCoach = false }

        coachMessages.append(CoachChatMessage(role: .user, text: trimmed))
        let placeholderID = UUID()
        coachMessages.append(CoachChatMessage(id: placeholderID, role: .coach, text: ""))

        let handlers = CoachActionHandlers(
            scheduleSummary: { @MainActor [weak self] in
                self?.integrations.buildScheduleToolSummary() ?? "Schedule unavailable."
            },
            statsSummary: { @MainActor [weak self] in
                self?.buildStatsToolSummary() ?? "Stats unavailable."
            },
            updateFocusNote: { @MainActor [weak self] note in
                guard let self else { return "Unable to save note." }
                self.updatePreferences { $0.userErgonomicNote = note }
                return "Saved ergonomic focus note: '\(note)'."
            },
            pauseMinutes: { @MainActor [weak self] mins in
                guard let self else { return "Unable to pause." }
                let clamped = max(5, min(240, mins))
                self.pauseFor(minutes: clamped)
                return "Paused stretch reminders for \(clamped) minutes."
            },
            prayerSummary: { @MainActor [weak self] in
                guard let self else { return "Prayer schedule unavailable." }
                return self.prayer.buildPrayerToolSummary(preferences: self.preferences.prayer)
            },
            startStretchForRegion: { @MainActor [weak self] region in
                guard let self else { return "Unable to start stretch." }
                self.triggerStretch(for: region)
                if region == .eyes {
                    return "Started a 20-20-20 eye reset nudge."
                }
                return "Started a guided \(region.displayName.lowercased()) stretch."
            }
        )

        let finalReply = await coachService.askCoachStreaming(
            question: trimmed,
            useAI: preferences.useOnDeviceCoach,
            localAIConfig: preferences.localAICoachConfig,
            handlers: handlers
        ) { [weak self] partial in
            guard let self else { return }
            self.coachChatReply = partial
            if let idx = self.coachMessages.firstIndex(where: { $0.id == placeholderID }) {
                self.coachMessages[idx].text = partial
            }
        }

        coachChatReply = finalReply
        if let idx = coachMessages.firstIndex(where: { $0.id == placeholderID }) {
            coachMessages[idx].text = finalReply
        }
        if coachMessages.count > 20 {
            coachMessages.removeFirst(coachMessages.count - 20)
        }
    }

    // MARK: - Prayer & Integration Convenience Forwarders

    /// Selects a Bosnia & Herzegovina / Sandžak `Vaktija.ba` city and populates its verified offline coordinates.
    func selectVaktijaLocation(_ loc: VaktijaLocation) {
        let canonicalID = VaktijaBAProvider.canonicalLocationID(loc.id, name: loc.name)
        updatePreferences { prefs in
            prefs.prayer.vaktijaLocationID = canonicalID
            prefs.prayer.vaktijaLocationName = loc.name
            prefs.prayer.cityName = loc.name
            prefs.prayer.countryName = "Bosnia and Herzegovina"
            prefs.prayer.timeZoneIdentifier = "Europe/Sarajevo"
            if let coords = BiHLocationCatalog.coordinates(for: loc.name) {
                prefs.prayer.latitude = coords.latitude
                prefs.prayer.longitude = coords.longitude
            }
        }
    }

    func selectVaktijaEULocation(_ loc: VaktijaEULocation) {
        updatePreferences { prefs in
            prefs.prayer.vaktijaEULocationID = loc.id
            prefs.prayer.vaktijaEULocationSlug = loc.slug
            prefs.prayer.vaktijaEULocationName = loc.name
            prefs.prayer.vaktijaEUCountryCode = loc.countryCode
            prefs.prayer.cityName = loc.name
            prefs.prayer.countryName = loc.displayCountryName
            prefs.prayer.latitude = loc.latitude
            prefs.prayer.longitude = loc.longitude
            prefs.prayer.timeZoneIdentifier = PrayerPreferences.defaultTimeZoneIdentifier(forEUCountryCode: loc.countryCode)
        }
    }

    func refreshPrayerScheduleNow() async {
        await prayer.refreshScheduleNow(preferences: preferences.prayer)
    }

    func markPrayerCompleted(_ prayerName: PrayerName) {
        prayer.markCompleted(prayerName)
        notificationManager.clearPrayerNotifications(for: prayerName)
        onDismissPrayerAlert?()
        syncEngineState()
    }

    func togglePrayerCompleted(_ prayerName: PrayerName) {
        prayer.toggleCompleted(prayerName)
        syncEngineState()
    }

    func snoozePrayer(_ prayerName: PrayerName, minutes: Int) {
        prayer.snooze(prayerName, minutes: minutes)
        notificationManager.clearPrayerNotifications(for: prayerName)
        onDismissPrayerAlert?()
    }

    func previewPrayerAlert() {
        dispatchPrayerAlert(prayer.makePreviewEvent(preferences: preferences.prayer))
    }

    func requestFocusAuthorization() async {
        await integrations.requestFocusAuthorization(preferences: preferences)
    }

    func requestCalendarAccessAndRefresh() async {
        await integrations.requestCalendarAccessAndRefresh(preferences: preferences, coachService: coachService)
        syncCalendarDigestToEngine()
    }

    func refreshIntegrationsNow() async {
        await integrations.refreshNow(preferences: preferences, coachService: coachService)
        syncCalendarDigestToEngine()
    }

    func signInMicrosoft365() async {
        await integrations.signInMicrosoft365(preferences: preferences, coachService: coachService)
        syncCalendarDigestToEngine()
    }

    /// Returns live 7-day or 30-day rhythm & meeting analytics incorporating today's in-progress `stats`.
    func workRhythm(days: Int, referenceDate: Date = Date()) -> WorkRhythmSummary {
        var liveHistory = history
        liveHistory.upsert(stats: stats, completedPrayers: prayer.status.completedPrayersToday)
        return WorkRhythmAnalyzer.analyze(
            history: liveHistory,
            adaptationProfile: learnedProfile,
            windowDays: days,
            endingAt: referenceDate
        )
    }

    private func refreshWorkRhythm() {
        workRhythm7d = workRhythm(days: 7)
    }

    private func syncCalendarDigestToEngine() {
        engine.applyCalendarMeetingDigest(integrations.todayMeetingDigest)
        syncEngineState()
        refreshWorkRhythm()
    }

    func checkForUpdatesNow() async {
        await updates.checkForUpdates(userInitiated: true, skippedVersion: preferences.skippedUpdateVersion)
    }

    /// Context-aware Dhikr category suggestions based on current work load and time of day.
    func preferredDhikrCategories(at now: Date = Date()) -> [DhikrCategory] {
        let hour = Calendar.current.component(.hour, from: now)
        if integrations.scheduleInsight.isHighCognitiveLoadContext || currentWorkContext.category == .videoOrComms {
            return [.istighfar, .tawakkul]
        }
        if hour >= 16 {
            return [.hamd, .salawat]
        }
        if preferences.prayer.dhikrRotationMode == .matchBreathing {
            return [.breathAnchor, .tasbih]
        }
        return []
    }

    // MARK: - Private Tick & Dispatch Loop

    private func observeAppSwitches() {
        if let existing = appActivationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(existing)
        }
        appActivationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bundleID = app?.bundleIdentifier
            Task { @MainActor [weak self] in
                guard let self, bundleID != Bundle.main.bundleIdentifier else { return }
                self.lastAppSwitchDate = Date()
            }
        }
    }

    private func configureNotificationsAndIntents() {
        notificationManager.configureIfPossible()
        notificationManager.onAction = { [weak self] actionID in
            guard let self else { return }
            switch actionID {
            case NotificationManager.startActionID:
                self.triggerStretchNow()
            case NotificationManager.snoozeActionID:
                self.snooze(minutes: 5)
            case NotificationManager.skipActionID:
                self.skipPendingBreak(kind: self.engine.currentPendingNudgeKind ?? .microStretch)
            default:
                break
            }
        }
        notificationManager.onPrayerAction = { [weak self] actionID, prayerName in
            guard let self else { return }
            switch actionID {
            case NotificationManager.markPrayedActionID:
                if let prayerName {
                    self.markPrayerCompleted(prayerName)
                }
            case NotificationManager.pauseForPrayerActionID:
                self.pauseFor(minutes: 15)
                self.onDismissPrayerAlert?()
            case NotificationManager.snoozePrayerActionID:
                if let prayerName {
                    self.snoozePrayer(prayerName, minutes: 5)
                }
            default:
                break
            }
        }
        notificationManager.onUpdateAction = { [weak self] actionID, versionString in
            guard let self else { return }
            switch actionID {
            case NotificationManager.updateSkipActionID:
                if let versionString {
                    self.updates.skipVersion(versionString: versionString)
                } else {
                    self.updates.skipAvailableUpdate()
                }
            case NotificationManager.updateLaterActionID:
                self.notificationManager.clearUpdateNotifications()
            default:
                // Default tap on the notification banner or "Review & Update" action opens About/Updates.
                self.onOpenUpdateWindow?()
            }
        }

        IntentBridge.startStretchHandler = { [weak self] in self?.triggerStretchNow() }
        IntentBridge.startEyeResetHandler = { [weak self] in self?.triggerEyeResetNow() }
        IntentBridge.snoozeHandler = { [weak self] mins in self?.snooze(minutes: mins) }
    }

    private func performTick(isOverlayVisible: Bool) {
        let now = Date()
        let media = MediaActivityProbe.currentState()

        if preferences.useFrontmostAppContext {
            let sampledWork = WorkContextProbe.currentFrontmostApp()
            if sampledWork.bundleID != Bundle.main.bundleIdentifier {
                currentWorkContext = sampledWork
            }
        }

        let scheduleEval = integrations.evaluateScheduleInsight(at: now)
        let workCategory: WorkAppCategory = preferences.useFrontmostAppContext ? currentWorkContext.category : .other
        let sittingMins = Int(engine.stats.continuousSittingSeconds / 60)
        let recentMeetingMins = engine.recentCompletedMeetingMinutes(at: now)
        let guidance = AdaptiveBreakPolicy.evaluate(
            at: now,
            workCategory: workCategory,
            scheduleInsight: scheduleEval.insight,
            adaptationProfile: engine.adaptationProfile,
            rhythmSummary: workRhythm7d,
            continuousSittingMinutes: sittingMins,
            recentMeetingMinutes: recentMeetingMins
        )
        currentAdaptiveGuidance = guidance
        let adaptiveMult = preferences.adaptToBehavior ? guidance.pacingMultiplier : 1.0

        let sinceAppSwitch = lastAppSwitchDate.map { max(0, now.timeIntervalSince($0)) }

        let snapshot = SignalSnapshot(
            now: now,
            hidIdleSeconds: hidProbe.secondsSinceLastInput(),
            isScreenLockedOrAsleep: hidProbe.isScreenLockedOrAsleep,
            isMicrophoneActive: media.isMicrophoneActive,
            isCameraActive: media.isCameraActive,
            isFullScreenPresentation: media.isFullScreenPresentation,
            isFocusModeActive: integrations.isFocusActiveIfEnabled(preferences),
            isTeamsRunning: media.isTeamsRunning,
            activeCalendarEvents: scheduleEval.active,
            upcomingCalendarEvents: scheduleEval.upcoming,
            teamsPresence: integrations.cachedTeamsPresence,
            manualPauseUntil: manualPauseUntil,
            isBreakOverlayVisible: isOverlayVisible,
            frontmostAppCategory: workCategory,
            frontmostAppName: preferences.useFrontmostAppContext ? currentWorkContext.appName : nil,
            scheduleInsight: scheduleEval.insight,
            adaptiveIntervalMultiplier: adaptiveMult,
            secondsSinceAppSwitch: sinceAppSwitch,
            isInPeakFocusWindow: preferences.adaptToBehavior && guidance.isPeakFocusProtectionActive
        )

        latestSnapshot = snapshot
        let action = engine.tick(snapshot: snapshot)

        if let prayerEvent = prayer.evaluateTick(
            at: now,
            snapshot: snapshot,
            preferences: preferences.prayer,
            waitForInputLullSeconds: preferences.waitForInputLullSeconds
        ) {
            dispatchPrayerAlert(prayerEvent)
        }

        syncEngineState()

        let isCalmForUpdateNotification = !snapshot.isMicrophoneActive
            && !snapshot.isCameraActive
            && !snapshot.isFullScreenPresentation
            && !snapshot.isFocusModeActive
            && !snapshot.isBreakOverlayVisible
        updates.deliverPendingNotificationIfCalm(isQuietContext: isCalmForUpdateNotification)

        if preferences.useOnDeviceCoach,
           engine.secondsUntilNextStretch <= 75,
           prewarmedRecommendation == nil,
           !isPrewarmingCoach {
            coachService.prewarmSessionIfNeeded()
            prewarmCoachRecommendation()
        }

        if Int(now.timeIntervalSince1970) % 30 == 0 {
            persistCurrentProgress()
            refreshWorkRhythm()
        }

        if prayer.shouldDeferStretch(at: now, preferences: preferences.prayer) {
            switch action {
            case .showNudge, .showEyeResetNudge, .escalateToFullScreen:
                return
            case .none, .dismissPrompts:
                break
            }
        }

        handleContextAction(action)
    }

    private func handleContextAction(_ action: ContextAction) {
        switch action {
        case .none:
            break
        case .showEyeResetNudge(let reason):
            let rec = coachService.instantRecommendation(context: makeCoachContext(kind: .eyeReset2020, reason: reason))
            soundService.play(.eyeReset, preferences: preferences, isSuppressedByContext: isSoundSuppressed)
            onShowNudge?(.eyeReset2020, rec, reason)
        case .showNudge(let kind, let reason):
            resolveRecommendation(for: kind, reason: reason) { [weak self] rec in
                guard let self else { return }
                self.currentActiveExercise = rec.exercise
                self.soundService.play(.nudge, preferences: self.preferences, isSuppressedByContext: self.isSoundSuppressed)
                // Deliver custom floating HUD when available; fall back to system notification only if HUD isn't wired.
                if let showNudge = self.onShowNudge {
                    showNudge(kind, rec, reason)
                } else {
                    self.notificationManager.postNudgeNotification(title: ContentText.exerciseName(rec.exercise), body: rec.coachingNote, withSystemSound: false)
                }
            }
        case .escalateToFullScreen(let kind, let reason):
            resolveRecommendation(for: kind, reason: reason) { [weak self] rec in
                self?.presentFullScreenOverlay(rec: rec, startEngineBreakKind: nil)
            }
        case .dismissPrompts:
            currentActiveExercise = nil
            onDismissAllPrompts?()
            notificationManager.clearPendingNotifications()
        }
    }

    private func resolveRecommendation(
        for kind: BreakKind,
        reason: String,
        deliver: @escaping @MainActor (BreakRecommendation) -> Void
    ) {
        if let cached = usablePrewarmedRecommendation(for: kind, insight: integrations.scheduleInsight) {
            prewarmedRecommendation = nil
            deliver(cached)
            prewarmCoachRecommendation()
            return
        }
        let context = makeCoachContext(kind: kind, reason: reason)
        Task { [weak self] in
            guard let self else { return }
            let rec = await self.coachService.recommendBreak(
                context: context,
                useAI: self.preferences.useOnDeviceCoach,
                localAIConfig: self.preferences.localAICoachConfig
            )
            deliver(rec)
            self.prewarmCoachRecommendation()
        }
    }

    private func presentFullScreenOverlay(rec: BreakRecommendation, startEngineBreakKind: BreakKind?) {
        currentActiveExercise = rec.exercise
        sessionShownExerciseIDs = [rec.exercise.id]
        if let kind = startEngineBreakKind {
            engine.startBreak(kind: kind)
            syncEngineState()
        }
        soundService.play(.stretchStart, preferences: preferences, isSuppressedByContext: isSoundSuppressed)
        onShowOverlay?(rec)
    }

    private func dispatchPrayerAlert(_ event: PrayerNotificationEvent) {
        if event.shouldPlaySound {
            let cue: SoundCueKind = event.alertKind == .prePrayer ? .prayerPreReminder : .prayerEntered
            soundService.play(
                cue,
                preferences: preferences,
                isSuppressedByContext: isSoundSuppressed,
                ignoreCallFocusSuppression: event.alertKind == .windowClosingUrgent
            )
        }
        // Avoid duplicate notifications: show custom Prayer HUD when desktop is active,
        // fall back to Notification Center only when HUD is unavailable or screen is locked.
        if let showPrayerHUD = onShowPrayerAlert, !hidProbe.isScreenLockedOrAsleep {
            showPrayerHUD(event)
        } else {
            notificationManager.postPrayerNotification(event: event, withSystemSound: false)
        }
    }

    private func persistCurrentProgress() {
        history.upsert(stats: stats, completedPrayers: prayer.status.completedPrayersToday)
        persistence.saveStats(stats)
        persistence.saveHistory(history)
        persistence.saveAdaptation(engine.adaptationProfile)
    }

    private func syncEngineState() {
        mode = engine.mode
        stats = engine.stats
        learnedProfile = engine.adaptationProfile
        adaptationInsight = preferences.adaptToBehavior ? engine.adaptationProfile.insightSummary() : nil
        onStatusDisplayUpdate?(mode, engine.secondsUntilNextStretch, prayer.status)
    }

    private func prewarmCoachRecommendation() {
        guard preferences.useOnDeviceCoach, !isPrewarmingCoach else { return }
        isPrewarmingCoach = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.isPrewarmingCoach = false }
            let kind: BreakKind = Int(self.engine.stats.continuousSittingSeconds / 60) >= 90 ? .walkingBreak : .microStretch
            let context = self.makeCoachContext(kind: kind, reason: "Adaptive movement break")
            self.prewarmedRecommendation = await self.coachService.recommendBreak(
                context: context,
                useAI: true,
                localAIConfig: self.preferences.localAICoachConfig
            )
        }
    }

    private func makeCoachContext(kind: BreakKind, reason: String) -> BreakCoachContext {
        let now = Date()
        let workCategory: WorkAppCategory = preferences.useFrontmostAppContext ? currentWorkContext.category : .other
        let appName: String? = preferences.useFrontmostAppContext ? currentWorkContext.appName : nil
        return BreakCoachContext(
            kind: kind,
            reason: reason,
            stats: engine.stats,
            userNote: preferences.userErgonomicNote,
            workCategory: workCategory,
            frontmostAppName: appName,
            scheduleInsight: integrations.scheduleInsight,
            adaptationProfile: preferences.adaptToBehavior ? engine.adaptationProfile : AdaptationProfile(),
            recentMeetingMinutes: engine.recentCompletedMeetingMinutes(at: now),
            rhythmSummary: workRhythm7d,
            now: now
        )
    }

    private func usablePrewarmedRecommendation(for kind: BreakKind, insight: ScheduleInsight) -> BreakRecommendation? {
        guard preferences.useOnDeviceCoach, let cached = prewarmedRecommendation else {
            return nil
        }
        guard cached.exercise.breakKind == kind else { return nil }
        if insight.shouldPreferShortSeatedBreak,
           (cached.exercise.requiresStanding || cached.exercise.durationSeconds > 35) {
            return nil
        }
        return cached
    }

    private func buildStatsToolSummary() -> String {
        let activeHours = String(format: "%.1f", stats.activeDeskSecondsToday / 3600.0)
        let sitMins = Int(stats.continuousSittingSeconds / 60)
        let modeDesc = currentWorkContext.appName.map { "\($0) (\(currentWorkContext.category.displayName))" } ?? currentWorkContext.category.displayName
        let adapted = adaptationInsight ?? "Still learning your daily rhythm"
        let activeDays7 = history.activeMovementDays(inLast: 7)
        let rhythm = workRhythm(days: 7)

        var extras: [String] = []
        if stats.effectiveMeetingCount > 0 || rhythm.totalMeetings > 0 {
            let avgMeetings = String(format: "%.1f", rhythm.averageMeetingsPerWorkDay)
            let heaviest = rhythm.heaviestMeetingPeriod.map { ", heaviest in \($0.displayName.lowercased())" } ?? ""
            extras.append("Meetings today: \(stats.effectiveMeetingCount) (\(stats.effectiveMeetingMinutes)m), 7d avg: \(avgMeetings)/day\(heaviest)")
        }
        if let peak = rhythm.peakFocusWindow {
            extras.append("Peak focus window: \(peak.formattedRange)")
        }
        if !currentAdaptiveGuidance.activePlanBadges.isEmpty {
            extras.append("Adaptive plan: \(currentAdaptiveGuidance.activePlanBadges.prefix(2).joined(separator: ", "))")
        }
        let extraSuffix = extras.isEmpty ? "" : " " + extras.joined(separator: ". ") + "."

        return "Active: \(activeHours)h, Current sitting bout: \(sitMins)m, Stretches: \(stats.stretchesCompleted), Eye resets: \(stats.eyeResetsCompleted), Away breaks: \(stats.naturalBreaksCredited), Active days (last 7d): \(activeDays7)/7, Mode: \(modeDesc). \(adapted).\(extraSuffix)"
    }
}
