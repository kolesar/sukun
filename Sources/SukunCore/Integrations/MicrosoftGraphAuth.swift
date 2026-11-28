import Foundation

public enum MicrosoftAuthError: LocalizedError, Sendable {
    case missingClientID
    case invalidURL
    case userCancelled
    case invalidState
    case missingAuthCode
    case tokenExchangeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .missingClientID:
            return "No MDM or default Entra Client ID configured. Expand Advanced below or use Apple Calendar (Internet Accounts)."
        case .invalidURL:
            return "Could not build the Microsoft sign-in URL."
        case .userCancelled:
            return "Microsoft sign-in was cancelled."
        case .invalidState:
            return "Microsoft OAuth state verification failed. Please try signing in again."
        case .missingAuthCode:
            return "No authorization code was returned by Microsoft."
        case .tokenExchangeFailed(let detail):
            return "Microsoft token exchange failed: \(detail)"
        }
    }

    static func mapped(from error: Error) -> Error {
        guard let oauth = error as? OAuth2Error else { return error }
        switch oauth {
        case .invalidURL: return MicrosoftAuthError.invalidURL
        case .userCancelled: return MicrosoftAuthError.userCancelled
        case .invalidState: return MicrosoftAuthError.invalidState
        case .missingAuthCode: return MicrosoftAuthError.missingAuthCode
        case .tokenExchangeFailed(let detail): return MicrosoftAuthError.tokenExchangeFailed(detail)
        }
    }
}

@MainActor
public final class MicrosoftGraphAuth {
    public static let callbackScheme = "sukun"
    public static let redirectURI = "sukun://auth"
    public static let scopes = "User.Read Calendars.Read Presence.Read offline_access"

    private let client: OAuth2PKCEClient

    public init(urlSession: URLSession = .shared) {
        self.client = OAuth2PKCEClient(urlSession: urlSession)
    }

    public func signIn(clientId: String, tenantId: String) async throws -> M365TokenBundle {
        let trimmedClient = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedClient.isEmpty else {
            throw MicrosoftAuthError.missingClientID
        }
        let tenant = normalizedTenant(tenantId)
        guard let authorizeURL = URL(string: "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0/authorize"),
              let tokenURL = URL(string: "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0/token") else {
            throw MicrosoftAuthError.invalidURL
        }

        let descriptor = OAuth2ProviderDescriptor(
            authorizeURL: authorizeURL,
            tokenURL: tokenURL,
            callbackScheme: Self.callbackScheme,
            redirectURI: Self.redirectURI,
            scopes: Self.scopes,
            extraAuthorizeQueryItems: [URLQueryItem(name: "response_mode", value: "query")],
            includeScopeInTokenRequests: true
        )

        do {
            let bundle = try await client.signIn(clientId: trimmedClient, descriptor: descriptor)
            try KeychainStore.saveTokenBundle(bundle)
            return bundle
        } catch {
            throw MicrosoftAuthError.mapped(from: error)
        }
    }

    public func validAccessToken(clientId: String, tenantId: String) async throws -> String? {
        guard var bundle = KeychainStore.loadTokenBundle() else {
            return nil
        }
        if !bundle.needsRefresh {
            return bundle.accessToken
        }
        let trimmedClient = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        let tenant = normalizedTenant(tenantId)
        guard let refreshToken = bundle.refreshToken,
              !trimmedClient.isEmpty,
              let tokenURL = URL(string: "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0/token") else {
            return bundle.accessToken
        }

        do {
            let refreshed = try await client.refreshToken(
                refreshToken: refreshToken,
                clientId: trimmedClient,
                tokenURL: tokenURL,
                scopes: Self.scopes
            )
            bundle.accessToken = refreshed.accessToken
            bundle.expiresAt = refreshed.expiresAt
            if let nextRefresh = refreshed.refreshToken {
                bundle.refreshToken = nextRefresh
            }
            try KeychainStore.saveTokenBundle(bundle)
            return bundle.accessToken
        } catch {
            throw MicrosoftAuthError.mapped(from: error)
        }
    }

    public func signOut() {
        KeychainStore.clearTokenBundle()
    }

    private func normalizedTenant(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "common" : trimmed
    }
}
