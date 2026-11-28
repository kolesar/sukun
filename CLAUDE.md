# Sukun for macOS

## What this is
An intelligent, evidence-based macOS 26+ menu bar wellness assistant (*Sukun* — سكون, calm stillness in motion) that adapts to your workday and optionally prioritizes daily prayers:
- Detects work start, stepping away (crediting natural breaks), active mic/camera calls, full-screen presentations, Focus mode, and typing/input lulls.
- Delivers calm 2-step gentle breaks with synthesized chimes (non-activating Tier-1 floating Liquid Glass HUD with hover-to-pause → optional Tier-2 low-cognitive-load full-screen overlay) plus 20-20-20 eye resets and 2-hour continuous sitting caps.
- Separates a slim glanceable menu-bar popover (`SettingsView`, `360×460`) from a dedicated `NavigationSplitView` Settings & Insights window (`SukunDashboardView`) containing anti-guilt 7/30-day rolling insights, an interactive Exercise Library, and full configuration—plus a 3-step first-run onboarding guide (`OnboardingView`).
- Optionally enables **Prayer First** scheduling (`Vaktija.ba` for BiH & Sandžak, `Vaktija.eu` across 6,600+ European locations, `AlAdhan` global API, and offline Jean Meeus astronomical calculation), custom seasonal/sunrise-relative rules with Takvim clamping, smart adaptive prayer notifications, and an optional breath-synced multi-language Dhikr card during stretches.
- Zero-config **Apple Calendar (`EventKit`)** automatically covers iCloud, Google, and Exchange calendars synced in macOS Internet Accounts, plus optional **Microsoft 365 & live Teams presence** (OAuth2 PKCE + Microsoft Graph).
- Uses Apple's on-device `FoundationModels` (`SystemLanguageModel`) for multi-turn streaming Break Coach conversations with 6 live tool handlers, daily reflections, personalized break selection, and private local calendar event classification—with deterministic rule-based fallbacks.

## Contributor Language Policy
All Swift source code, comments, identifiers, default UI copy, and documentation must remain strictly in **English**. Multi-language localized strings belong exclusively inside explicit data structures such as `DhikrItem.translations`.

## Build & Run
```bash
swift build                  # compile
swift test                   # run unit tests (34 Swift Testing tests)
./scripts/build-app.sh       # build signed build/Sukun.app bundle (with Resources/AppIcon.icns)
open Package.swift           # open in Xcode, then ⌘R
```

## Architecture
- **SukunCore** (`Sources/SukunCore/`):
  - `Models/` — `ErgonomicModels` (including `DailyHistoryStore` & `SittingBoutBucket`), `ExerciseLibrary` (12 clinical PT desk stretches, 20-20-20 eye reset, circulation walk, research facts), `ContextModels`
  - `Context/` — `HIDActivityProbe`, `MediaActivityProbe` (CoreAudio + CoreMediaIO + presentation options + Teams detection), `FocusStatusProbe`, `WorkContextProbe`, `ScheduleAnalyzer`, `ContextEngine` (deterministic state machine)
  - `Integrations/` — `OAuth2PKCEClient` (shared PKCE + CSRF state validation + `AuthorizedHTTPClient` + `SharedISO8601Parser`), `KeychainStore` (unified `OAuthTokenBundle`), `EventKitCalendarService` (iCloud/Google/Exchange via macOS Internet Accounts), `MicrosoftGraphAuth`, `MicrosoftGraphService`, `SSOConfiguration`
  - `Intelligence/` — `BreakCoachService` (`FoundationModels` `@Generable` coach + multi-turn streaming chat with 6 live tool handlers + daily reflection + event classifier + deterministic fallback), `AdaptationProfile` (contextual bandit across time × work mode × load + exercise affinity)
  - `Audio/` — `SoundCueService` (in-memory synthesized chimes + system sounds, call/Focus auto-mute with urgent override)
  - `Prayer/` — `PrayerModels` (SSOT `effectiveTimeZone`, `activeLocationLabel`, `cacheKey`), `PrayerScheduleProvider` (`Strategy` protocol, `PrayerClockParser`, `DiskJSONCache`), `VaktijaBAProvider`, `VaktijaEUProvider`, `AlAdhanProvider`, `PrayerTimesService` (Facade), `AstronomicalPrayerCalculator`, `PrayerScheduleEngine`, `DhikrLibrary`
- **Sukun** (`Sources/Sukun/`):
  - `App.swift` — `@main` `SukunApp` + thin `AppDelegate` lifecycle adapter + macOS app menu (`⌘,`, `⌘W`, `⌘Q`)
  - `Coordinators/` — `PersistenceStore` (`ErgonomicPersistence` protocol + `UserDefaultsPersistenceStore` with legacy suite migration), `PrayerCoordinator`, `IntegrationCoordinator`, `AppCoordinator`
  - `UI/` — `WindowManager` (`OverlayWindow`, `NudgePanel`, `PassthroughHostingView`, animated floating HUD builder with pre-measured width sizing, stacked Prayer/Stretch HUD placement, Dashboard & Onboarding window lifecycle, multi-monitor overlay windows, shortcut routing)
  - `Views/` — `OnboardingView` (3-step first-run guide) and `Views/Settings/`:
    - `SukunDashboardView` (`NavigationSplitView` sidebar shell & `DashboardRouter`)
    - `InsightsView` (anti-guilt 7/30-day rolling rhythm, sitting-bout distribution, body region balance, private 7-day prayer rhythm, multi-turn streaming Break Coach)
    - `GeneralSettingsTabView` (break intervals, sitting cap, active hours, `SMAppService` Launch at Login, setup replay)
    - `PrayerFirstTabView` (providers, location search, custom rules, adaptive alerts, Dhikr settings)
    - `SmartAudioTabView` (gentle delivery, live Stretch & 20-20-20 HUD preview buttons, sound cues, breathing pacer, contextual bandit stats)
    - `CalendarsTabView` (local sensors, zero-config Apple Calendar, Microsoft 365 & live Teams presence)
    - `ExerciseLibraryView` (region-filtered exercise catalog with live animated previews, guided steps, safety cues & `"Why This Works"` citations)
    - `SettingsComponents` (KeyPath binding helper, cached `SettingsFormatters`, `StatBadge`, `SignalChip`)
  - `SettingsView.swift` — Slim `360×460` menu-bar popover (live countdown, sitting meter, compact Prayer card, 1-click actions, quick Coach chips, Dashboard links)
  - `FloatingNudgeView.swift` — Tier-1 Liquid Glass HUD & 20-20-20 eye card (SF Symbol badge, posture/duration tag, calm default mode, hover-to-pause escalation, `Start Now`, `5m`, `15m`, `Skip`, exact exercise handoff)
  - `PrayerNudgeView.swift` — Floating Prayer First HUD (exact start time pill `HH:mm`, full prayer window `HH:mm – HH:mm`, `Mark Prayed`, `Pause 15m`, `5m`, `Dismiss`)
  - `OverlayView.swift` — Tier-2 calm full-screen Liquid Glass break overlay (3 quiet focal points, breath-synced posture silhouette, single step cue, optional Dhikr card with `D`/`Z` shortcuts, auto-fading chrome, `Esc`/`⌘W`/`⌘Q` exits)
  - `ExerciseAnimationView.swift` — Breath-synced posture silhouette animations
  - `NotificationManager.swift` — Actionable `UNUserNotificationCenter` support for stretch breaks and prayer reminders (`.app` bundle guarded)
  - `SukunAppIntents.swift` — `AppIntents` / Siri / Shortcuts integration
- **Tests** (`Tests/SukunTests/`): 34 Swift Testing unit tests covering `ContextEngine`, `ExerciseLibrary`, `DailyHistoryStore`, `AdaptationProfile`, Graph/PKCE/OAuth2 CSRF state, `PrayerScheduleEngine`, `PrayerModels` SSOT, `AstronomicalPrayerCalculator`, `PrayerTimesService` decoders, and `DhikrLibrary`.

## Requirements
- macOS 26.0+
- Swift 6.2+ / Xcode 26+
