<p align="center">
  <img src="docs/logo.png" width="110" alt="Sukun App Icon" />
</p>

<h1 align="center">Sukun</h1>

<p align="center">
  <em>Calm posture, clear vision, protected flow, and Prayer First scheduling for macOS.</em>
</p>

<p align="center">
  <a href="https://www.apple.com/macos/"><img src="https://img.shields.io/badge/macOS-26.0%2B-0A84FF?logo=apple&logoColor=white" alt="Platform" /></a>
  <a href="https://swift.org/"><img src="https://img.shields.io/badge/Swift-6.2-F05138?logo=swift&logoColor=white" alt="Swift" /></a>
  <a href="#build--run"><img src="https://img.shields.io/badge/Swift%20Testing-79%20passing-34C759" alt="Tests" /></a>
  <a href="#license"><img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License" /></a>
</p>

An intelligent, privacy-first macOS menu bar wellness assistant that protects your **posture**, **vision**, **deep-work flow**, and optional **daily prayer schedule**—built natively with SwiftUI, AppKit, Apple's on-device `FoundationModels`, and optional local AI runtimes (Ollama & LM Studio).

### Why *Sukun*?

*Sukun* (سكون) is Arabic for stillness, tranquility, and a calm resting pause. Long hours at a screen easily pull us into tense, uninterrupted tunnel vision—so **Sukun** is built around intentional pauses that care for your spine, eyes, and breath without breaking your best work. By listening to meetings, typing flow, and prayer windows first, it brings quiet rhythm rather than noisy interruptions.

---

## Download & Install

1. Download the latest `Sukun-v*-macos-arm64.zip` from [**GitHub Releases**](https://github.com/kolesar/sukun/releases/latest), unzip it, and drag **Sukun.app** into `/Applications`.
2. Because public GitHub Actions builds are ad-hoc signed (open-source, without a paid Apple Developer ID certificate), macOS Gatekeeper will block the first launch with *"Apple could not verify Sukun"*. Clear the browser quarantine flag and launch once with:
   ```bash
   xattr -dr com.apple.quarantine /Applications/Sukun.app && open /Applications/Sukun.app
   ```
   *(Alternatively, open **System Settings → Privacy & Security → Open Anyway**.)*
3. Future in-app updates via **Settings → About → Check for Updates** swap the bundle atomically without adding browser quarantine.

---

## Screenshots

### Menu Bar Popover & Floating Corner HUDs

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/popover.png" alt="Slim Menu Bar Popover" width="320" />
      <br />
      <strong>Slim Menu Bar Popover</strong>
      <br />
      <sub>Glanceable break countdown, sitting-bout meter, compact Prayer First status, 1-click actions, and quick Coach chips</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/floating-huds.png" alt="Floating Liquid Glass HUDs" width="340" />
      <br />
      <strong>Tier-1 Collapsible Floating Liquid Glass HUDs</strong>
      <br />
      <sub>Non-activating corner cards with 64×64 corner-token collapse, linear prayer-window progress bar, in-HUD exercise switching, hover-to-pause, and snooze controls</sub>
    </td>
  </tr>
</table>

### Calm Full-Screen Break Overlay

<p align="center">
  <img src="docs/screenshots/overlay.png" alt="Tier-2 Calm Full-Screen Break Overlay" width="760" />
  <br />
  <strong>Tier-2 Restorative Full-Screen Overlay</strong>
  <br />
  <sub>Low-cognitive-load break sanctuary with unified Lottie vector motion animations, distance-readable step cues, optional breath-paired Dhikr card, and auto-fading controls</sub>
</p>

### Dedicated Settings & Wellness Dashboard

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/overview.png" alt="Live Overview & Quick Actions" width="420" />
      <br />
      <strong>Live Overview &amp; Quick Actions</strong>
      <br />
      <sub>Glanceable break cadence, sitting-bout health, active calendar &amp; prayer status, and inline permission discovery banners</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/insights.png" alt="Calm Insights, Work Rhythm & On-Device Break Coach" width="420" />
      <br />
      <strong>Calm Insights, Work Rhythm &amp; Break Coach</strong>
      <br />
      <sub>Meetings &amp; day shape, local 24h peak-focus rhythm, anti-guilt 7/30-day rolling consistency, sitting-bout health, and streaming local AI coach</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/exercises.png" alt="Exercise Library" width="420" />
      <br />
      <strong>Evidence-Based Exercise Library</strong>
      <br />
      <sub>Browse all 13 stretches &amp; eye resets by body region with unified Lottie vector motion previews, guided steps, safety cues, and scientific citations</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/prayer-first.png" alt="Prayer First Settings" width="420" />
      <br />
      <strong>Prayer First (Vaktija.ba / Vaktija.eu / AlAdhan)</strong>
      <br />
      <sub>6,600+ European &amp; Bosnian Takvim locations (with traditional Bosnian prayer names), custom seasonal Jamaat rules with Takvim clamping, adaptive alerts, and multi-language Dhikr</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/smart-audio.png" alt="Smart Delivery, Audio, Breath Pacing & Local AI Coach" width="420" />
      <br />
      <strong>Smart Delivery, Audio &amp; Local AI Coach</strong>
      <br />
      <sub>Gentle corner-card delivery, synthesized chimes, breathing pacer, adaptive break policy, and 1-click Local AI detection (Apple Intelligence, Ollama &amp; LM Studio)</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/calendars.png" alt="Local Context Sensors, Apple Calendar & Microsoft 365" width="420" />
      <br />
      <strong>Local Context Sensors &amp; Calendar Presence</strong>
      <br />
      <sub>Hardware mic/cam detection, Focus status, zero-config Apple Calendar (iCloud, Google &amp; Exchange), and optional Microsoft 365 &amp; live Teams presence</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/general.png" alt="General, 10-Language & Appearance Settings" width="420" />
      <br />
      <strong>General, 10-Language &amp; Appearance Settings</strong>
      <br />
      <sub>Overflow-proof runtime language switching (10 languages incl. Arabic &amp; Urdu RTL), adaptive appearance control, work hours, and Launch at Login</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/about-updates.png" alt="About & Zero-Dependency GitHub Releases Updater" width="420" />
      <br />
      <strong>About &amp; Calm Self-Updating Releases</strong>
      <br />
      <sub>Rate-limit-safe GitHub Releases detection, SHA-256 &amp; optional Ed25519 verification, context-aware update notifications, and 1-click atomic installation</sub>
    </td>
  </tr>
</table>

---

## Core Features

### Ergonomics, Vision & Flow Protection
- **Context-Aware Engine (`ContextEngine`)**: Detects work start on first input, credits natural away breaks (stepping away resets posture and eye timers), and defers interruptions during active mic/camera calls, full-screen presentations, macOS Focus / Do Not Disturb, or active typing bursts.
- **Calm 2-Tier Collapsible Liquid Glass Delivery**:
  - **Tier 1 (`FloatingNudgeView` & `CollapsibleHUDFrame`)**: Starts as a quiet, non-activating corner card showing body region, duration, posture (`Seated` / `Standing`), **in-HUD exercise switching (`Choose another`)**, and snooze (`5m` / `15m`) options. Collapse any floating HUD down to a unobtrusive **`64×64` corner token** (with no accidental dismiss action while collapsed) and click to re-expand anytime. Never hijacks your screen by default (*"Whenever you're ready"*), with optional auto-escalation that **pauses on hover**. Clicking **Start stretch** opens the exact exercise shown on the card.
  - **Tier 2 (`OverlayView`)**: A serene multi-display full-screen break overlay designed around 3 quiet focal points—unified Lottie vector exercise guidance, single distance-readable step cue, and an optional contemplative slot (breath-synced Dhikr or brief safety cue)—with auto-fading chrome, breathing pacer (**4-4-6 Resonance** or **Physiological Sigh**), calm timer mode, and optional eyes-free voice cues.
- **Evidence-Based Movement Library & Unified Lottie Motion (`ExerciseLibrary`, `MotionAssetCatalog` & `ExerciseAnimationView`)**: 12 physical-therapy desk stretches targeting neck, shoulders, thoracic spine, wrists/median nerve, hips, and calves plus the **20-20-20** eye reset and 2-hour continuous sitting circulation walks—paired with **13 bundled Lottie JSON vector animations** rendered natively across the Exercise Library, Floating HUDs, and Full-Screen Overlay alongside ergonomic science citations.
- **Work Rhythm, Meeting Insights & Anti-Guilt Analytics (`WorkRhythmAnalyzer`, `InsightsView` & `DailyHistoryStore`)**:
  - **Meetings & Day Shape**: Summarizes today's meeting count, total meeting time, and longest uninterrupted focus block locally from your calendars.
  - **Daily Rhythm & Peak Focus**: Tracks hourly active computer minutes locally on-device to visualize your 24-hour energy shape and identify peak focus windows.
  - **Anti-Guilt Consistency**: 7-day and 30-day rolling rhythm (*"No streaks · Rest days count"*), sitting-bout health distribution (`<30m`, `30–60m`, `60m+`), body region balance with 1-click targeted stretches, and a private, non-gamified 7-day prayer rhythm view.
- **Science-Backed Adaptive Break Policy & Contextual Bandit (`AdaptiveBreakPolicy` & `AdaptationProfile`)**: Pairs on-device contextual bandit learning (time of day, work mode, exercise affinity) with deterministic ergonomic rules—protecting peak-focus flow, preferring standing resets after lunch, suggesting upper-body decompression after meetings, and tightening cadence during afternoon energy dips.
- **Multi-Turn Streaming On-Device & Local AI Coach (`BreakCoachService` & `LocalAICoachBackend`)**: Uses Apple's on-device `FoundationModels` (`SystemLanguageModel`) with live tool-calling (query schedule, check stats, update focus note, pause reminders, inspect next prayer, or start a targeted stretch), daily reflections, and local calendar event classification—plus automatic or explicit fallback to **local OpenAI-compatible AI servers (Ollama `127.0.0.1:11434`, LM Studio `127.0.0.1:1234`, or custom local URL)** with 1-click **`Detect local AI`** discovery and deterministic rule-based fallbacks when offline.
- **Zero-Config Calendars, Discoverability & Presence**: Native **Apple Calendar (`EventKit`)** automatically reads iCloud, Google, and Exchange calendars synced in macOS Internet Accounts with zero OAuth setup—surfaced via calm inline permission banners (`SukunInlineBanner`), a sidebar status dot, and persistent local code signing (`scripts/build-app.sh`) so macOS privacy grants survive rebuilds—plus optional **Microsoft 365 & Live Teams Presence** (OAuth2 PKCE + CSRF state validation, MDM/Company Portal SSO awareness).
- **Lightweight 3-Step Onboarding (`OnboardingView`)**: Welcomes new users with calm defaults across work rhythm, optional Prayer First setup, Apple Calendar access, and Launch at Login (`SMAppService`).
- **Overflow-Proof 10-Language & RTL Design System (`SukunLocalizer`, `LocalizationController` & `SukunMolecules`)**: Full runtime interface localization (English, Bosnian, German, Turkish, French, Arabic with RTL layout, Urdu with RTL layout, Albanian, Slovenian, Macedonian) backed by adaptive `SukunSegmentedControl`, `SukunFlowLayout`, and `ViewThatFits` rows verified overflow-free across all 10 languages, a global keyboard shortcut (`⌃⌥B`), and WCAG 2.2 AA contrast-adaptive components.
- **Calm Zero-Dependency GitHub Releases Updater (`AppUpdateService` & `UpdateCoordinator`)**:
  - Checks GitHub Releases via a CDN-backed `latest.json` manifest (with a `302` `/releases/latest` redirect fallback) so routine checks never hit GitHub's 60 req/hr unauthenticated API limit.
  - Notifies users gently only outside active calls, Focus mode, full-screen presentations, and break overlays—paired with a persistent menu-bar popover banner and sidebar badge.
  - Verifies downloads with streaming **SHA-256**, optional **Ed25519 (`CryptoKit`)** cryptographic signatures, `ditto` extraction, bundle ID / anti-downgrade checks, and `SecStaticCodeCheckValidity`, then swaps the bundle atomically via `FileManager.replaceItemAt(..., options: .usingNewMetadataOnly)` with a detached relauncher.
- **Siri & Shortcuts (`SukunAppIntents`)**: Start stretches, pause breaks, or check posture telemetry via macOS Shortcuts and Siri.

### Prayer First (Optional Salah & Dhikr Companion)
Designed to prioritize obligatory prayers ahead of desk breaks while respecting meetings, typing flow, and authentic jurisprudence rules:

- **Multiple Schedule Providers (`PrayerScheduleProvider` Strategy + `PrayerTimesService` Facade)**:
  - **Vaktija.ba (`VaktijaBAProvider`)**: Official Takvim prayer times for **117 cities** across Bosnia & Herzegovina and Sandžak, cached monthly to disk, with authentic Bosnian Takvim prayer names (**Zora**, **Podne**, **Ikindija**, **Akšam**, **Jacija**) when Bosnian is active.
  - **Vaktija.eu (`VaktijaEUProvider`)**: Official European Takvim & Islamic community prayer times across **6,600+ cities in 26 European countries** (Germany, Austria, Switzerland, Sweden, France, Netherlands, Luxembourg, etc.) with country filter and diacritic/alias search.
  - **AlAdhan API (`AlAdhanProvider`)**: Global prayer schedules supporting Diyanet, Muslim World League (MWL), ISNA, Egyptian, Umm Al-Qura, Karachi, MUIS, Kuwait, Qatar, Tehran, and Moonsighting Committee calculation methods, plus Standard and Hanafi Asr schools.
  - **Offline Astronomical Calculator (`AstronomicalPrayerCalculator`)**: Zero-dependency Jean Meeus solar engine with high-latitude twilight adjustments (Middle of the Night, Seventh of the Night, Twilight Angle).
- **Custom Per-Prayer Scheduling Rules (`PrayerScheduleEngine`)**:
  - Configure per-prayer rules such as seasonal fixed times (e.g., Bosnian Jamaat preset: **Dhuhr at 13:30 summer / 12:30 winter**) or sunrise-relative offsets (e.g., **Fajr 30 min before sunrise**).
  - **Safety Clamping**: Ensures a custom time never triggers earlier than the valid Takvim/astronomical start time.
- **Smart, Adaptive Prayer Alerts & Menu Bar Indicator**:
  - **Prayer-Ready Status Bar Icon**: Displays a subtle crescent/status badge in the macOS menu bar whenever an obligatory prayer window is active and hasn't been marked prayed yet.
  - Waits for a natural typing pause (`waitForInputLullSeconds`) before presenting non-urgent reminders.
  - Delivers quiet banners without chimes during calls, screen sharing, or Focus—escalating audibly only when a prayer window is closing soon (`urgentWindowEndingMinutes`).
  - Automatically defers desk stretches right before an upcoming prayer (`deferStretchMinutesBeforePrayer`).
  - Redesigned collapsible floating HUD (`PrayerNudgeView`) displaying the exact prayer start time pill (`HH:mm`), a **linear prayer-window elapsed progress bar** to window end, **Mark as prayed**, **Remind me in 15 min**, and **Dismiss reminder** actions, plus `64×64` corner-token collapse—cleanly stacked above stretch cards with zero overlap, paired with actionable `UNUserNotificationCenter` notifications.
- **Optional Breath-Synced Dhikr During Stretch Breaks (`DhikrLibrary`)**:
  - Toggleable contemplative card on the full-screen stretch overlay (`D` shortcut) and quick rotation (`Z` shortcut), persisted across restarts with an interactive 1/10 browser in Settings.
  - Includes verified Arabic text, transliteration, authentic citation, breath-pairing cues, and translations in **English, Bosnian, German, Turkish, French, Indonesian, or Arabic Only**.

---

## Overlay Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `Space` | Pause / resume current stretch timer |
| `Return` / `Enter` | Complete break and reset sitting timer |
| `N` or `→` | Switch to another stretch exercise |
| `S` | Snooze break for 5 minutes |
| `B` | Toggle breathing cadence (4-4-6 / Physiological Sigh) |
| `V` | Toggle eyes-free voice cues |
| `M` | Mute / unmute audio for current session |
| `T` | Toggle calm timer mode (hide ticking seconds) |
| `D` | Show / hide optional Dhikr card |
| `Z` | Cycle to next Dhikr entry |
| `Esc` / `⌘W` / `⌘.` | Dismiss / skip break overlay |
| `⌘,` | Open Settings & Insights window |
| `⌘Q` | Quit Sukun |

---

## Requirements

- **macOS 26.0+**
- **Xcode 26+** / **Swift 6.2+**

---

## Build & Run

```bash
# Compile package targets
swift build

# Run unit tests (Swift Testing — 79 tests)
swift test

# Build signed app bundle at build/Sukun.app (auto-detects stable signing identity when available)
./scripts/build-app.sh

# Run headless automated UI & visual snapshot verification (28 checks)
build/Sukun.app/Contents/MacOS/Sukun --uitest /tmp/sukun-uitest

# Package a GitHub Release archive (.zip via ditto, .sha256, and latest.json)
./scripts/release-package.sh 1.3.0 9

# Launch the menu bar app
open build/Sukun.app

# Or open in Xcode (⌘R to run)
open Package.swift
```

---

## Publishing Releases & Software Updates

Sukun ships with an automated GitHub Actions release pipeline ([`.github/workflows/release.yml`](.github/workflows/release.yml)) and zero-dependency packaging scripts:

1. **(Optional, Recommended) Enable Ed25519 Cryptographic Signing:**
   ```bash
   swift scripts/generate-update-keys.swift
   ```
   - Add the printed **public key** to [`Info.plist`](Info.plist) under `<key>SukunUpdatePublicEDKey</key>`.
   - Save the printed **private key** in GitHub under **Settings → Secrets and variables → Actions → `SUKUN_ED25519_PRIVATE_KEY`** (never commit private keys to Git).
2. **Publish a New Release:**
   ```bash
   git tag -a v1.3.0 -m "Sukun v1.3.0"
   git push origin v1.3.0
   ```
   GitHub Actions runs `swift test`, packages `Sukun.app` with `ditto`, verifies standalone bundle resources (localization + Lottie motion assets) and code signature, computes SHA-256 (and optional Ed25519 signature), publishes the GitHub Release assets, and uploads `latest.json` last so installed clients never encounter a 404.

---

## Architecture

```text
Resources/
└── AppIcon.icns                     # Liquid Glass macOS icon compiled for Sukun.app

Sources/SukunCore/
├── Audio/          # SoundCueService (in-memory synthesized chimes + system sounds)
├── Context/        # ContextEngine, HIDActivityProbe, MediaActivityProbe, FocusStatusProbe,
│                   # WorkContextProbe, ScheduleAnalyzer
├── Integrations/   # OAuth2PKCEClient, KeychainStore, EventKitCalendarService,
│                   # MicrosoftGraphAuth, MicrosoftGraphService, SSOConfiguration
├── Intelligence/   # BreakCoachService (FoundationModels streaming + tools), LocalAICoachBackend
│                   # (Ollama / LM Studio loopback client), AdaptationProfile,
│                   # AdaptiveBreakPolicy, WorkRhythmAnalyzer
├── Localization/   # SukunLocalizer & 10 bundled JSON catalogs (incl. RTL & Bosnian Takvim names)
├── Models/         # ErgonomicModels (incl. DailyHistoryStore), ExerciseLibrary, ContextModels,
│                   # AccessibilityContrast
├── Motion/         # MotionAssetCatalog & 13 bundled Lottie JSON vector exercise animations
├── Prayer/         # PrayerModels, PrayerScheduleProvider, VaktijaBAProvider, VaktijaEUProvider,
│                   # AlAdhanProvider, PrayerTimesService, AstronomicalPrayerCalculator,
│                   # PrayerScheduleEngine, BiHLocationCatalog, CitySearch, DhikrLibrary, DhikrPresentation
└── Updates/        # AppVersion, AppUpdateModels, AppUpdateService (SHA-256/Ed25519 + ditto atomic install)

Sources/Sukun/
├── App.swift                        # @main SukunApp, --uitest entry & slim AppDelegate lifecycle adapter
├── Coordinators/
│   ├── PersistenceStore.swift       # ErgonomicPersistence protocol + UserDefaultsPersistenceStore
│   ├── PrayerCoordinator.swift      # Prayer First schedules, location catalogs, Dhikr & alerts
│   ├── IntegrationCoordinator.swift # Apple Calendar, M365/Teams, Focus & schedule insights
│   ├── UpdateCoordinator.swift      # Background GitHub Releases checks, calm alerts & 1-click installs
│   └── AppCoordinator.swift         # Composed domain orchestrator & coach session bridge
├── Diagnostics/
│   └── SukunUITestRunner.swift      # Headless --uitest visual & structural verification runner
├── UI/
│   ├── DesignSystem/                # SukunDesignTokens, SukunAtoms (incl. SukunFlowLayout),
│   │                                # SukunMolecules (incl. SukunInlineBanner, SukunSegmentedControl),
│   │                                # CollapsibleHUDFrame (64×64 corner-token HUD wrapper)
│   ├── GlobalHotKeyService.swift    # System-wide ⌃⌥B break toggle
│   ├── LocalizationController.swift # Runtime language & appearance switching
│   └── WindowManager.swift          # Status item (.prayerReady), popover, Dashboard, HUDs & overlays
├── Views/
│   ├── OnboardingView.swift         # 3-step first-run setup guide with calm defaults
│   └── Settings/
│       ├── SukunDashboardView.swift # Dedicated NavigationSplitView Settings & Insights window
│       ├── OverviewTabView.swift    # Live dashboard overview, quick status cards & inline banners
│       ├── InsightsView.swift       # Meetings & day shape, 24h rhythm, 7/30d consistency & AI chat
│       ├── GeneralSettingsTabView.swift # Language, theme, break rhythm, work hours & Launch at Login
│       ├── PrayerFirstTabView.swift # Takvim/AlAdhan providers, custom rules & 10-Dhikr browser
│       ├── SmartAudioTabView.swift  # Gentle delivery, HUD previews, audio, breathing & Local AI Coach
│       ├── CalendarsTabView.swift   # Local sensors, zero-config Apple Calendar & M365 SSO
│       ├── ExerciseLibraryView.swift # Categorized exercise browser, Lottie animations & science notes
│       ├── AboutTabView.swift       # Live version, Software Updates card, privacy & keyboard shortcuts
│       └── SettingsComponents.swift # KeyPath binding helper, cached formatters & badges
├── SettingsView.swift               # Slim menu-bar popover with calm update & calendar banners
├── FloatingNudgeView.swift          # Tier-1 collapsible Liquid Glass stretch HUD with exercise swap
├── PrayerNudgeView.swift            # Collapsible Prayer First HUD with linear window progress bar
├── OverlayView.swift                # Tier-2 calm full-screen stretch overlay & Dhikr card
├── ExerciseAnimationView.swift      # Native SwiftUI Canvas renderer for bundled Lottie JSON motion
├── NotificationManager.swift        # Actionable UNUserNotificationCenter alerts (breaks, prayer & updates)
└── SukunAppIntents.swift            # Siri & Shortcuts AppIntents

Tests/SukunTests/
├── AppUpdateServiceTests.swift
├── CitySearchTests.swift
├── ContextEngineTests.swift
├── ExerciseAndIntegrationTests.swift
├── FeatureParityTests.swift
├── LocalizationAndDesignTests.swift
├── PrayerAndDhikrTests.swift
├── VaktijaAndCacheIntegrityTests.swift
└── WorkRhythmAndAdaptivePolicyTests.swift
```

---

## Privacy & Security

- **100% Local Context Sensing**: HID idle timing, hourly work rhythm buckets, active mic/camera state, Focus mode, rolling 30-day wellness history, and private prayer rhythm stay strictly on your Mac—no analytics or telemetry ever leave your device.
- **On-Device & Local Loopback Intelligence**: `FoundationModels` coaching, daily reflections, and calendar event classification run locally on Apple Silicon; optional Ollama / LM Studio backends talk strictly to your local loopback endpoint (`127.0.0.1`).
- **Secure Credentials**: Optional Microsoft 365 / Teams integration uses **OAuth2 PKCE + CSRF state verification** with tokens stored in the **macOS Keychain**.

---

## Contributing

Contributions are warmly welcomed! All Swift code, comments, identifiers, and documentation in this repository must remain strictly in **English**.

- **Add Exercises**: Extend `ExerciseLibrary.exercises` in [ExerciseLibrary.swift](Sources/SukunCore/Models/ExerciseLibrary.swift).
- **Add Dhikr Entries or Languages**: Extend `DhikrLanguage` in [PrayerModels.swift](Sources/SukunCore/Prayer/PrayerModels.swift) and add verified texts/translations in [DhikrLibrary.swift](Sources/SukunCore/Prayer/DhikrLibrary.swift).
- **Add Prayer Schedule Providers**: Implement `PrayerScheduleProvider` in [PrayerScheduleProvider.swift](Sources/SukunCore/Prayer/PrayerScheduleProvider.swift), register it in [PrayerTimesService.swift](Sources/SukunCore/Prayer/PrayerTimesService.swift), and add unit tests in `Tests/SukunTests/`.

---

## License

MIT — see [Package.swift](Package.swift) for target configuration.
