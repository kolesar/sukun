import SukunCore
import SwiftUI

struct CalendarsTabView: View {
    @Bindable var coordinator: AppCoordinator
    @State private var showMSAdvanced = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            localSensorsSection
            appleCalendarSection
            microsoft365Section
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var localSensorsSection: some View {
        GroupBox("Local Context Sensors (Zero Sign-In)") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Detect mic, camera & full-screen presentations", isOn: coordinator.binding(\.detectHardwareCalls))
                    .font(.system(size: 12))

                HStack(spacing: 8) {
                    SignalChip(label: "Mic", active: coordinator.latestSnapshot.isMicrophoneActive)
                    SignalChip(label: "Cam", active: coordinator.latestSnapshot.isCameraActive)
                    SignalChip(label: "Teams App", active: coordinator.latestSnapshot.isTeamsRunning)
                    SignalChip(label: "Focus", active: coordinator.latestSnapshot.isFocusModeActive)
                }

                Toggle("Respect macOS Focus / Do Not Disturb", isOn: coordinator.binding(\.detectFocusMode))
                    .font(.system(size: 12))

                if coordinator.preferences.detectFocusMode {
                    if coordinator.integrations.focusCanRequestAccess {
                        Button("Allow Focus Status Access") {
                            Task { await coordinator.requestFocusAuthorization() }
                        }
                        .font(.system(size: 11))
                        .buttonStyle(.bordered)
                    } else {
                        Text(coordinator.integrations.focusStatusText)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var appleCalendarSection: some View {
        GroupBox("Apple Calendar · Zero-Config (iCloud, Google & Exchange)") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Enable Apple Calendar integration", isOn: Binding(
                    get: { coordinator.preferences.useAppleCalendar },
                    set: { val in
                        coordinator.updatePreferences { $0.useAppleCalendar = val }
                        if val {
                            Task { await coordinator.requestCalendarAccessAndRefresh() }
                        }
                    }
                ))
                .font(.system(size: 12))

                Text(coordinator.integrations.appleCalendarStatusText)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let nextEvent = coordinator.integrations.nextUpcomingEvent {
                    Label(
                        "Next: \(nextEvent.title) (\(SettingsFormatters.relativeDate(nextEvent.startDate)))",
                        systemImage: "calendar.badge.clock"
                    )
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }

                HStack {
                    Text("Reads Google, Exchange, and iCloud calendars synced in macOS Internet Accounts—no OAuth tokens needed.")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Internet Accounts…") {
                        coordinator.integrations.openSystemInternetAccounts()
                    }
                    .font(.system(size: 10))
                    .buttonStyle(.bordered)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var microsoft365Section: some View {
        GroupBox("Microsoft 365 & Live Teams Presence") {
            VStack(alignment: .leading, spacing: 8) {
                if coordinator.integrations.ssoCapabilities.hasCompanyPortal {
                    Label("Company Portal Enterprise SSO detected", systemImage: "checkmark.shield.fill")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.blue)
                }

                Toggle("Enable Microsoft Graph & Teams Presence", isOn: coordinator.binding(\.useMicrosoft365))
                    .font(.system(size: 12))

                if coordinator.preferences.useMicrosoft365 {
                    HStack {
                        if coordinator.integrations.isM365SignedIn {
                            Button("Sync Now") {
                                Task { await coordinator.refreshIntegrationsNow() }
                            }
                            .buttonStyle(.bordered)

                            Button("Sign Out") {
                                coordinator.integrations.signOutMicrosoft365()
                            }
                            .buttonStyle(.bordered)
                        } else {
                            Button("Connect Microsoft 365") {
                                if coordinator.integrations.effectiveMSClientID(for: coordinator.preferences).isEmpty {
                                    showMSAdvanced = true
                                }
                                Task { await coordinator.signInMicrosoft365() }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.blue)
                        }
                    }

                    if let m365Status = coordinator.integrations.m365StatusMessage {
                        Text(m365Status)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let presence = coordinator.latestSnapshot.teamsPresence {
                        Text("Teams Presence: \(presence.availability) · \(presence.activity)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.blue)
                    }

                    DisclosureGroup(
                        coordinator.integrations.ssoCapabilities.hasManagedMSConfig
                            ? "Advanced (MDM-configured)"
                            : "Advanced: Custom Entra App ID",
                        isExpanded: $showMSAdvanced
                    ) {
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("Entra App Client ID (UUID)", text: coordinator.binding(\.msClientId))
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 11, design: .monospaced))

                            TextField("Tenant ID (common / organizations / GUID)", text: coordinator.binding(\.msTenantId))
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 11, design: .monospaced))

                            Text("Redirect URI: sukun://auth")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.top, 4)
                    }
                    .font(.system(size: 11, weight: .medium))
                }
            }
            .padding(.vertical, 4)
        }
    }
}
