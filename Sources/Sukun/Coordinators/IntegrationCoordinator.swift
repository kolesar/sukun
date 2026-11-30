import Foundation
import Observation
import SukunCore

/// Actionable state when the user has Apple Calendar enabled in Sukun but macOS permission isn't granted yet (SSOT).
enum AppleCalendarPermissionPrompt: Equatable {
    case requestAccess
    case openSystemSettings
}

/// Dedicated coordinator managing Apple Calendar (EventKit), Microsoft 365 / Teams Presence OAuth,
/// Focus status permissions, and meeting schedule analysis (SRP).
@Observable
@MainActor
final class IntegrationCoordinator {
    var focusAuthorized: Bool = false
    var focusCanRequestAccess: Bool = false
    var focusStatusText: String = "Not requested yet"
    var appleCalendarAuthorized: Bool = false
    var appleCalendarCanRequestAccess: Bool = false
    var appleCalendarNeedsSystemSettings: Bool = false
    var appleCalendarStatusText: String = "Disabled"
    var syncedCalendarSources: [String] = []
    var ssoCapabilities = SSOConfiguration.detectCapabilities()
    var isM365SignedIn: Bool = false
    var m365StatusMessage: String?
    var nextUpcomingEvent: CalendarEventSummary?
    var scheduleInsight: ScheduleInsight = .empty
    var todayMeetingDigest: DailyMeetingDigest = .empty

    private(set) var cachedCalendarEvents: [CalendarEventSummary] = []
    private(set) var cachedTeamsPresence: TeamsPresenceSnapshot?

    private let focusProbe: FocusStatusProbe
    private let eventKitService: EventKitCalendarService
    private let msAuth: MicrosoftGraphAuth
    private let msGraph: MicrosoftGraphService

    private static let summaryTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter
    }()

    init(
        focusProbe: FocusStatusProbe = FocusStatusProbe(),
        eventKitService: EventKitCalendarService = EventKitCalendarService(),
        msAuth: MicrosoftGraphAuth = MicrosoftGraphAuth(),
        msGraph: MicrosoftGraphService = MicrosoftGraphService()
    ) {
        self.focusProbe = focusProbe
        self.eventKitService = eventKitService
        self.msAuth = msAuth
        self.msGraph = msGraph
    }

    // MARK: - Client Configuration (SSOT via SSOConfiguration)

    func effectiveMSClientID(for preferences: ErgonomicPreferences) -> String {
        SSOConfiguration.effectiveMSClientID(userOverride: preferences.msClientId)
    }

    func effectiveMSTenantID(for preferences: ErgonomicPreferences) -> String {
        SSOConfiguration.effectiveMSTenantID(userOverride: preferences.msTenantId)
    }

    func isFocusActiveIfEnabled(_ preferences: ErgonomicPreferences) -> Bool {
        preferences.detectFocusMode ? focusProbe.isFocused() : false
    }

    // MARK: - Startup & System Permissions

    func restoreSavedSessions() {
        if let bundle = KeychainStore.loadTokenBundle() {
            isM365SignedIn = true
            if let identity = bundle.accountEmail ?? bundle.accountDisplayName {
                m365StatusMessage = "Connected as \(identity)"
            } else {
                m365StatusMessage = "Connected to Microsoft 365"
            }
        }
    }

    func refreshSystemFlags(preferences: ErgonomicPreferences) {
        if !focusProbe.isUsageDescriptionConfigured {
            focusAuthorized = false
            focusCanRequestAccess = false
            focusStatusText = "Unavailable (missing NSFocusStatusUsageDescription)"
        } else {
            let status = focusProbe.authorizationStatus
            focusAuthorized = (status == .authorized)
            focusCanRequestAccess = (status == .notDetermined)
            switch status {
            case .authorized:
                focusStatusText = "Connected to macOS Focus"
            case .notDetermined:
                focusStatusText = "Not requested yet"
            case .denied:
                focusStatusText = "Denied in System Settings → Privacy & Security → Focus"
            case .restricted:
                focusStatusText = "Restricted by system policy"
            @unknown default:
                focusStatusText = "Unavailable"
            }
        }

        ssoCapabilities = SSOConfiguration.detectCapabilities()

        if !eventKitService.isUsageDescriptionConfigured {
            appleCalendarAuthorized = false
            appleCalendarCanRequestAccess = false
            appleCalendarNeedsSystemSettings = false
            appleCalendarStatusText = "Unavailable (run Sukun.app bundle)"
            syncedCalendarSources = []
            return
        }

        syncedCalendarSources = eventKitService.syncedAccountLabels()

        switch eventKitService.authorizationStatus {
        case .fullAccess:
            appleCalendarAuthorized = true
            appleCalendarCanRequestAccess = false
            appleCalendarNeedsSystemSettings = false
            if preferences.useAppleCalendar {
                if syncedCalendarSources.isEmpty {
                    appleCalendarStatusText = "Connected (reads Apple, Exchange/Outlook & Google calendars)"
                } else {
                    appleCalendarStatusText = "Connected · \(syncedCalendarSources.joined(separator: ", "))"
                }
            } else {
                appleCalendarStatusText = "Authorized (currently off)"
            }
        case .notDetermined:
            appleCalendarAuthorized = false
            appleCalendarCanRequestAccess = true
            appleCalendarNeedsSystemSettings = false
            appleCalendarStatusText = "Not requested yet"
        case .denied, .restricted:
            appleCalendarAuthorized = false
            appleCalendarCanRequestAccess = false
            appleCalendarNeedsSystemSettings = true
            appleCalendarStatusText = "Permission denied in System Settings → Privacy → Calendars"
        case .writeOnly:
            appleCalendarAuthorized = false
            appleCalendarCanRequestAccess = false
            appleCalendarNeedsSystemSettings = true
            appleCalendarStatusText = "Full calendar read access required"
        @unknown default:
            appleCalendarAuthorized = false
            appleCalendarCanRequestAccess = false
            appleCalendarNeedsSystemSettings = false
            appleCalendarStatusText = "Unavailable"
        }
    }

    /// Single Source of Truth for whether Apple Calendar needs user action to grant macOS permission.
    func appleCalendarPermissionPrompt(preferences: ErgonomicPreferences) -> AppleCalendarPermissionPrompt? {
        guard preferences.useAppleCalendar else { return nil }
        if appleCalendarCanRequestAccess { return .requestAccess }
        if appleCalendarNeedsSystemSettings { return .openSystemSettings }
        return nil
    }

    func isAppleCalendarAuthorized(preferences: ErgonomicPreferences) -> Bool {
        preferences.useAppleCalendar && appleCalendarAuthorized
    }

    func needsCalendarAttention(preferences: ErgonomicPreferences) -> Bool {
        appleCalendarPermissionPrompt(preferences: preferences) != nil
    }

    func requestFocusAuthorization(preferences: ErgonomicPreferences) async {
        _ = await focusProbe.requestAuthorizationIfNeeded()
        refreshSystemFlags(preferences: preferences)
    }

    func requestCalendarAccessAndRefresh(
        preferences: ErgonomicPreferences,
        coachService: BreakCoachService
    ) async {
        let granted = await eventKitService.requestFullAccess()
        refreshSystemFlags(preferences: preferences)
        if granted {
            await refreshNow(preferences: preferences, coachService: coachService)
        }
    }

    func openSystemInternetAccounts() {
        SSOConfiguration.openSystemInternetAccounts()
    }

    func openCalendarPrivacySettings() {
        SSOConfiguration.openSystemCalendarPrivacy()
    }

    // MARK: - Microsoft 365 OAuth Sign-In / Sign-Out

    func signInMicrosoft365(preferences: ErgonomicPreferences, coachService: BreakCoachService) async {
        do {
            m365StatusMessage = "Opening Microsoft SSO..."
            var bundle = try await msAuth.signIn(
                clientId: effectiveMSClientID(for: preferences),
                tenantId: effectiveMSTenantID(for: preferences)
            )
            isM365SignedIn = true
            if let profile = try? await msGraph.fetchProfile(accessToken: bundle.accessToken) {
                bundle.accountDisplayName = profile.displayName
                bundle.accountEmail = profile.mail ?? profile.userPrincipalName
                try? KeychainStore.saveTokenBundle(bundle)
                m365StatusMessage = "Connected as \(bundle.accountDisplayName ?? bundle.accountEmail ?? "Microsoft User")"
            } else {
                m365StatusMessage = "Connected to Microsoft 365"
            }
            await refreshNow(preferences: preferences, coachService: coachService)
        } catch {
            m365StatusMessage = error.localizedDescription
        }
    }

    func signOutMicrosoft365() {
        msAuth.signOut()
        isM365SignedIn = false
        cachedTeamsPresence = nil
        cachedCalendarEvents.removeAll { $0.source == .microsoftOutlook }
        m365StatusMessage = "Signed out"
    }

    // MARK: - Live Polling & Schedule Insight

    func refreshNow(preferences: ErgonomicPreferences, coachService: BreakCoachService) async {
        refreshSystemFlags(preferences: preferences)

        let now = Date()
        let cal = Calendar.current
        let startOfDay = cal.startOfDay(for: now)
        let endOfDay = cal.date(byAdding: .day, value: 1, to: startOfDay) ?? now.addingTimeInterval(12 * 3600)
        let windowStart = min(startOfDay, now.addingTimeInterval(-3600))
        let windowEnd = max(endOfDay, now.addingTimeInterval(4 * 3600))
        var combinedEvents: [CalendarEventSummary] = []

        if preferences.useAppleCalendar && eventKitService.hasReadAccess {
            let ekEvents = eventKitService.fetchEvents(from: windowStart, to: windowEnd)
            combinedEvents.append(contentsOf: ekEvents)
        }

        if preferences.useMicrosoft365 && isM365SignedIn {
            do {
                if let token = try await msAuth.validAccessToken(
                    clientId: effectiveMSClientID(for: preferences),
                    tenantId: effectiveMSTenantID(for: preferences)
                ) {
                    async let presenceTask = msGraph.fetchTeamsPresence(accessToken: token)
                    async let calendarTask = msGraph.fetchCalendarView(accessToken: token, from: windowStart, to: windowEnd)

                    let (presence, outlookEvents) = try await (presenceTask, calendarTask)
                    cachedTeamsPresence = presence
                    combinedEvents.append(contentsOf: outlookEvents)
                    m365StatusMessage = "Synced · \(presence.activity)"
                }
            } catch {
                m365StatusMessage = "Sync warning: \(error.localizedDescription)"
            }
        } else {
            cachedTeamsPresence = nil
        }

        if preferences.useOnDeviceCoach && !combinedEvents.isEmpty {
            combinedEvents = await coachService.classifyEvents(combinedEvents, useAI: true)
        }

        // Compute today's full-day meeting digest for local rhythm & meeting insights
        todayMeetingDigest = WorkRhythmAnalyzer.makeDailyMeetingDigest(
            events: combinedEvents,
            on: now,
            calendar: cal
        )

        let liveHorizonEnd = now.addingTimeInterval(4 * 3600)
        let liveHorizonStart = now.addingTimeInterval(-3600)
        cachedCalendarEvents = combinedEvents.filter { $0.endDate >= liveHorizonStart && $0.startDate <= liveHorizonEnd }
        nextUpcomingEvent = cachedCalendarEvents
            .filter { $0.startDate > now && $0.classification != .personalOrAway }
            .sorted { $0.startDate < $1.startDate }
            .first

        _ = evaluateScheduleInsight(at: now)
    }

    @discardableResult
    func evaluateScheduleInsight(at now: Date) -> (
        active: [CalendarEventSummary],
        upcoming: [CalendarEventSummary],
        insight: ScheduleInsight
    ) {
        let active = cachedCalendarEvents.filter { $0.isActive(at: now) }
        let upcoming = cachedCalendarEvents.filter { $0.startDate > now }
        let insight = ScheduleAnalyzer.analyze(activeEvents: active, upcomingEvents: upcoming, now: now)
        scheduleInsight = insight
        return (active, upcoming, insight)
    }

    func buildScheduleToolSummary(at now: Date = Date()) -> String {
        let upcoming = cachedCalendarEvents
            .filter { $0.endDate > now && $0.classification != .personalOrAway }
            .sorted { $0.startDate < $1.startDate }
        if upcoming.isEmpty {
            return "No busy meetings in the next 4 hours. Great open window for regular breaks."
        }
        let lines = upcoming.prefix(4).map { event in
            "\(Self.summaryTimeFormatter.string(from: event.startDate))–\(Self.summaryTimeFormatter.string(from: event.endDate)): \(event.title) [\(event.classification.rawValue), \(event.load.rawValue)]"
        }.joined(separator: "; ")
        if let banner = scheduleInsight.summaryBanner {
            return "\(banner). Upcoming: \(lines)"
        }
        return "Upcoming: \(lines)"
    }
}
