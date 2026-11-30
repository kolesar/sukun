import SukunCore
import SwiftUI

struct CalendarsTabView: View {
    @Bindable var coordinator: AppCoordinator
    @State private var showMSAdvanced = false

    private var loc: LocalizationController { coordinator.localization }

    var body: some View {
        VStack(alignment: .leading, spacing: SukunSpace.lg) {
            localSensorsSection
            appleCalendarSection
            microsoft365Section
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var localSensorsSection: some View {
        SukunCard {
            SukunEyebrow(text: loc.t("calendars.noticeEyebrow", fallback: "LOCAL CONTEXT SENSORS (ZERO SIGN-IN)"))

            Toggle(loc.t("calendars.hardware", fallback: "Detect mic, camera & full-screen presentations"), isOn: coordinator.binding(\.detectHardwareCalls))
                .font(SukunType.body)

            SukunFlowLayout(spacing: 8, lineSpacing: 8) {
                SignalChip(label: "Mic", active: coordinator.latestSnapshot.isMicrophoneActive)
                SignalChip(label: "Cam", active: coordinator.latestSnapshot.isCameraActive)
                SignalChip(label: "Teams", active: coordinator.latestSnapshot.isTeamsRunning)
                SignalChip(label: "Focus", active: coordinator.latestSnapshot.isFocusModeActive)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Toggle("Respect macOS Focus / Do Not Disturb", isOn: coordinator.binding(\.detectFocusMode))
                .font(SukunType.body)

            if coordinator.preferences.detectFocusMode {
                if coordinator.integrations.focusCanRequestAccess {
                    Button("Allow Focus Status Access") {
                        Task { await coordinator.requestFocusAuthorization() }
                    }
                    .font(SukunType.captionMedium)
                    .buttonStyle(.bordered)
                } else {
                    Text(coordinator.integrations.focusStatusText)
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var appleCalendarSection: some View {
        SukunCard {
            SukunEyebrow(text: "APPLE CALENDAR · ZERO-CONFIG (ICLOUD, GOOGLE & EXCHANGE)")

            Toggle("Enable Apple Calendar integration", isOn: Binding(
                get: { coordinator.preferences.useAppleCalendar },
                set: { val in
                    coordinator.updatePreferences { $0.useAppleCalendar = val }
                    if val {
                        Task { await coordinator.requestCalendarAccessAndRefresh() }
                    }
                }
            ))
            .font(SukunType.body)

            Text(coordinator.integrations.appleCalendarStatusText)
                .font(SukunType.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if coordinator.preferences.useAppleCalendar {
                if coordinator.integrations.appleCalendarCanRequestAccess {
                    Button(loc.t("calendarBanner.allowAction", fallback: "Allow Calendar Access")) {
                        Task { await coordinator.requestCalendarAccessAndRefresh() }
                    }
                    .font(SukunType.captionMedium)
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                } else if coordinator.integrations.appleCalendarNeedsSystemSettings {
                    Button(loc.t("calendarBanner.settingsAction", fallback: "Open Privacy Settings…")) {
                        coordinator.integrations.openCalendarPrivacySettings()
                    }
                    .font(SukunType.captionMedium)
                    .buttonStyle(.bordered)
                }
            }

            if let nextEvent = coordinator.integrations.nextUpcomingEvent {
                Label(
                    "Next: \(nextEvent.title) (\(SettingsFormatters.relativeDate(nextEvent.startDate)))",
                    systemImage: "calendar.badge.clock"
                )
                .font(SukunType.captionMedium)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: SukunSpace.md) {
                    Text("Reads Google, Exchange, and iCloud calendars synced in macOS Internet Accounts — no OAuth tokens needed.")
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: SukunSpace.sm)
                    Button("Internet Accounts…") {
                        coordinator.integrations.openSystemInternetAccounts()
                    }
                    .font(SukunType.captionMedium)
                    .buttonStyle(.bordered)
                    .fixedSize(horizontal: true, vertical: false)
                }

                VStack(alignment: .leading, spacing: SukunSpace.sm) {
                    Text("Reads Google, Exchange, and iCloud calendars synced in macOS Internet Accounts — no OAuth tokens needed.")
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Internet Accounts…") {
                        coordinator.integrations.openSystemInternetAccounts()
                    }
                    .font(SukunType.captionMedium)
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private var microsoft365Section: some View {
        SukunCard {
            SukunEyebrow(text: loc.t("calendars.m365", fallback: "MICROSOFT 365 & LIVE TEAMS PRESENCE"))

            if coordinator.integrations.ssoCapabilities.hasCompanyPortal {
                SukunBadge(text: "Company Portal Enterprise SSO detected", symbol: "checkmark.shield.fill", tint: .blue)
            }

            Toggle("Enable Microsoft Graph & Teams Presence", isOn: coordinator.binding(\.useMicrosoft365))
                .font(SukunType.body)

            if coordinator.preferences.useMicrosoft365 {
                HStack {
                    if coordinator.integrations.isM365SignedIn {
                        Button(loc.t("common.refresh", fallback: "Sync Now")) {
                            Task { await coordinator.refreshIntegrationsNow() }
                        }
                        .font(SukunType.captionMedium)
                        .buttonStyle(.bordered)

                        Button("Sign Out") {
                            coordinator.integrations.signOutMicrosoft365()
                        }
                        .font(SukunType.captionMedium)
                        .buttonStyle(.bordered)
                    } else {
                        Button(loc.t("calendars.connect", fallback: "Connect Microsoft 365")) {
                            if coordinator.integrations.effectiveMSClientID(for: coordinator.preferences).isEmpty {
                                showMSAdvanced = true
                            }
                            Task { await coordinator.signInMicrosoft365() }
                        }
                        .font(SukunType.captionMedium)
                        .buttonStyle(.borderedProminent)
                        .tint(.blue)
                    }
                }

                if let m365Status = coordinator.integrations.m365StatusMessage {
                    Text(m365Status)
                        .font(SukunType.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let presence = coordinator.latestSnapshot.teamsPresence {
                    Text("Teams Presence: \(presence.availability) · \(presence.activity)")
                        .font(SukunType.captionMedium)
                        .foregroundStyle(.blue)
                }

                DisclosureGroup(
                    coordinator.integrations.ssoCapabilities.hasManagedMSConfig
                        ? "Advanced (MDM-configured)"
                        : "Advanced: Custom Entra App ID",
                    isExpanded: $showMSAdvanced
                ) {
                    VStack(alignment: .leading, spacing: 6) {
                        TextField(loc.t("calendars.clientId", fallback: "Entra App Client ID (UUID)"), text: coordinator.binding(\.msClientId))
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12, design: .monospaced))

                        TextField(loc.t("calendars.tenant", fallback: "Tenant ID (common / organizations / GUID)"), text: coordinator.binding(\.msTenantId))
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12, design: .monospaced))

                        Text("Redirect URI: sukun://auth")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)
                }
                .font(SukunType.callout)
            }
        }
    }
}
