import AppKit
import AuthenticationServices
import Foundation

public struct SSOCapabilities: Equatable, Sendable {
    public let hasCompanyPortal: Bool
    public let hasMicrosoftSSOExtension: Bool
    public let hasManagedMSConfig: Bool

    public init(
        hasCompanyPortal: Bool,
        hasMicrosoftSSOExtension: Bool,
        hasManagedMSConfig: Bool
    ) {
        self.hasCompanyPortal = hasCompanyPortal
        self.hasMicrosoftSSOExtension = hasMicrosoftSSOExtension
        self.hasManagedMSConfig = hasManagedMSConfig
    }
}

public enum SSOConfiguration {
    public static func effectiveMSClientID(userOverride: String) -> String {
        firstNonEmpty([
            userOverride,
            UserDefaults.standard.string(forKey: "MSClientID"),
            Bundle.main.object(forInfoDictionaryKey: "MSDefaultClientID") as? String
        ]) ?? ""
    }

    public static func effectiveMSTenantID(userOverride: String) -> String {
        let trimmedOverride = userOverride.trimmingCharacters(in: .whitespacesAndNewlines)
        return firstNonEmpty([
            trimmedOverride.caseInsensitiveCompare("common") == .orderedSame ? nil : trimmedOverride,
            UserDefaults.standard.string(forKey: "MSTenantID"),
            Bundle.main.object(forInfoDictionaryKey: "MSDefaultTenantID") as? String,
            trimmedOverride
        ]) ?? "common"
    }

    @MainActor
    public static func detectCapabilities() -> SSOCapabilities {
        let fm = FileManager.default
        let hasCompanyPortal = fm.fileExists(atPath: "/Applications/Company Portal.app")
        let hasExtensionBundle = fm.fileExists(atPath: "/Applications/Company Portal.app/Contents/PlugIns/Mac SSO Extension.appex")
        let ssoProviderAvailable: Bool
        if let entraURL = URL(string: "https://login.microsoftonline.com") {
            ssoProviderAvailable = ASAuthorizationSingleSignOnProvider(identityProvider: entraURL).canPerformAuthorization
        } else {
            ssoProviderAvailable = false
        }
        let hasManagedMS = !(firstNonEmpty([
            UserDefaults.standard.string(forKey: "MSClientID"),
            Bundle.main.object(forInfoDictionaryKey: "MSDefaultClientID") as? String
        ]) ?? "").isEmpty

        return SSOCapabilities(
            hasCompanyPortal: hasCompanyPortal,
            hasMicrosoftSSOExtension: hasExtensionBundle || ssoProviderAvailable,
            hasManagedMSConfig: hasManagedMS
        )
    }

    @MainActor
    public static func openSystemInternetAccounts() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    @MainActor
    public static func openSystemCalendarPrivacy() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    private static func firstNonEmpty(_ candidates: [String?]) -> String? {
        for raw in candidates {
            if let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
                return trimmed
            }
        }
        return nil
    }
}
