import AppKit
import AuthenticationServices
import CryptoKit
import Foundation

// MARK: - PKCE Primitive

public struct PKCEPair: Sendable {
    public let codeVerifier: String
    public let codeChallenge: String

    public static func generate() -> PKCEPair {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let verifier = base64URLEncode(Data(bytes))
        let digest = SHA256.hash(data: Data(verifier.utf8))
        let challenge = base64URLEncode(Data(digest))
        return PKCEPair(codeVerifier: verifier, codeChallenge: challenge)
    }

    public static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

// MARK: - OAuth2 Errors & Configuration

public enum OAuth2Error: LocalizedError, Equatable, Sendable {
    case invalidURL
    case userCancelled
    case invalidState
    case missingAuthCode
    case tokenExchangeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Could not construct OAuth endpoint URL."
        case .userCancelled:
            return "Sign-in was cancelled."
        case .invalidState:
            return "OAuth state verification failed. Please try signing in again."
        case .missingAuthCode:
            return "No authorization code was returned by the identity provider."
        case .tokenExchangeFailed(let detail):
            return "Token exchange failed: \(detail)"
        }
    }
}

public struct OAuth2ProviderDescriptor: Sendable {
    public let authorizeURL: URL
    public let tokenURL: URL
    public let callbackScheme: String
    public let redirectURI: String
    public let scopes: String
    public let extraAuthorizeQueryItems: [URLQueryItem]
    public let includeScopeInTokenRequests: Bool

    public init(
        authorizeURL: URL,
        tokenURL: URL,
        callbackScheme: String,
        redirectURI: String,
        scopes: String,
        extraAuthorizeQueryItems: [URLQueryItem] = [],
        includeScopeInTokenRequests: Bool = false
    ) {
        self.authorizeURL = authorizeURL
        self.tokenURL = tokenURL
        self.callbackScheme = callbackScheme
        self.redirectURI = redirectURI
        self.scopes = scopes
        self.extraAuthorizeQueryItems = extraAuthorizeQueryItems
        self.includeScopeInTokenRequests = includeScopeInTokenRequests
    }
}

// MARK: - Shared OAuth2 + PKCE Client

@MainActor
public final class OAuth2PKCEClient: NSObject, ASWebAuthenticationPresentationContextProviding {
    private let urlSession: URLSession
    private var activeSession: ASWebAuthenticationSession?

    public init(urlSession: URLSession = .shared) {
        self.urlSession = urlSession
        super.init()
    }

    public func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        NSApp.keyWindow
            ?? NSApp.mainWindow
            ?? NSApp.windows.first { $0.isVisible && $0.screen != nil }
            ?? NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
                styleMask: [],
                backing: .buffered,
                defer: false
            )
    }

    public func signIn(
        clientId: String,
        descriptor: OAuth2ProviderDescriptor,
        prefersEphemeralWebBrowserSession: Bool = false
    ) async throws -> OAuthTokenBundle {
        let pkce = PKCEPair.generate()
        let state = UUID().uuidString

        var components = URLComponents(url: descriptor.authorizeURL, resolvingAgainstBaseURL: false)
        var items: [URLQueryItem] = [
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "redirect_uri", value: descriptor.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: descriptor.scopes),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: pkce.codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        items.append(contentsOf: descriptor.extraAuthorizeQueryItems)
        components?.queryItems = items

        guard let authURL = components?.url else {
            throw OAuth2Error.invalidURL
        }

        let callbackURL: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: authURL,
                callbackURLScheme: descriptor.callbackScheme
            ) { url, error in
                if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    continuation.resume(throwing: OAuth2Error.userCancelled)
                    return
                }
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let url else {
                    continuation.resume(throwing: OAuth2Error.missingAuthCode)
                    return
                }
                continuation.resume(returning: url)
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = prefersEphemeralWebBrowserSession
            self.activeSession = session
            if !session.start() {
                self.activeSession = nil
                continuation.resume(throwing: OAuth2Error.tokenExchangeFailed("Could not start authentication session."))
            }
        }

        activeSession = nil

        let code = try Self.extractValidatedAuthCode(from: callbackURL, expectedState: state)

        var params: [String: String] = [
            "client_id": clientId,
            "code": code,
            "redirect_uri": descriptor.redirectURI,
            "grant_type": "authorization_code",
            "code_verifier": pkce.codeVerifier
        ]
        if descriptor.includeScopeInTokenRequests {
            params["scope"] = descriptor.scopes
        }
        return try await requestToken(tokenURL: descriptor.tokenURL, formParams: params)
    }

    public func refreshToken(
        refreshToken: String,
        clientId: String,
        tokenURL: URL,
        scopes: String? = nil
    ) async throws -> OAuthTokenBundle {
        var params: [String: String] = [
            "client_id": clientId,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token"
        ]
        if let scopes {
            params["scope"] = scopes
        }
        return try await requestToken(tokenURL: tokenURL, formParams: params)
    }

    /// Validates OAuth2 callback query parameters (`error`, CSRF `state`, and `code`).
    public static func extractValidatedAuthCode(from callbackURL: URL, expectedState: String) throws -> String {
        let queryItems = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?.queryItems
        if let errDesc = queryItems?.first(where: { $0.name == "error_description" })?.value, !errDesc.isEmpty {
            throw OAuth2Error.tokenExchangeFailed(errDesc)
        }
        if let err = queryItems?.first(where: { $0.name == "error" })?.value, !err.isEmpty {
            throw OAuth2Error.tokenExchangeFailed(err)
        }
        guard let returnedState = queryItems?.first(where: { $0.name == "state" })?.value,
              returnedState == expectedState else {
            throw OAuth2Error.invalidState
        }
        guard let code = queryItems?.first(where: { $0.name == "code" })?.value, !code.isEmpty else {
            throw OAuth2Error.missingAuthCode
        }
        return code
    }

    /// Encodes form parameters per `application/x-www-form-urlencoded`, escaping `+` explicitly.
    public static func formURLEncodedBody(_ formParams: [String: String]) -> Data? {
        var bodyComponents = URLComponents()
        bodyComponents.queryItems = formParams
            .sorted { $0.key < $1.key }
            .map { URLQueryItem(name: $0.key, value: $0.value) }
        let encoded = bodyComponents.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return encoded?.data(using: .utf8)
    }

    private func requestToken(tokenURL: URL, formParams: [String: String]) async throws -> OAuthTokenBundle {
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formURLEncodedBody(formParams)

        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw OAuth2Error.tokenExchangeFailed("No HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw OAuth2Error.tokenExchangeFailed(bodyText)
        }

        struct TokenResponse: Decodable {
            let access_token: String
            let refresh_token: String?
            let expires_in: Int
        }

        let decoded = try JSONDecoder().decode(TokenResponse.self, from: data)
        return OAuthTokenBundle(
            accessToken: decoded.access_token,
            refreshToken: decoded.refresh_token,
            expiresAt: Date().addingTimeInterval(TimeInterval(decoded.expires_in))
        )
    }
}

// MARK: - Shared Authenticated HTTP Client & Date Parsing (DRY)

public enum AuthorizedHTTPClient {
    public static func get(
        url: URL,
        bearerToken: String,
        extraHeaders: [String: String] = [:],
        session: URLSession = .shared,
        errorDomain: String
    ) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (key, value) in extraHeaders {
            request.setValue(value, forHTTPHeaderField: key)
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
            let text = String(data: data, encoding: .utf8) ?? ""
            throw NSError(
                domain: errorDomain,
                code: statusCode,
                userInfo: [NSLocalizedDescriptionKey: "\(errorDomain) API error (\(statusCode)): \(text)"]
            )
        }
        return data
    }
}

/// Thread-safe shared ISO-8601 & UTC timestamp parser avoiding per-event formatter heap allocations.
public final class SharedISO8601Parser: @unchecked Sendable {
    public static let shared = SharedISO8601Parser()

    private let lock = NSLock()
    private let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
    private let graphMicrosFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSSSSS"
        return f
    }()
    private let graphSecondsFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f
    }()

    private init() {}

    public func formatInternetDateTime(_ date: Date) -> String {
        lock.withLock {
            isoPlain.string(from: date)
        }
    }

    public func parseFlexibleTimestamp(_ raw: String, assumeUTCWhenZoneOmitted: Bool = false) -> Date? {
        lock.withLock {
            if let date = isoFractional.date(from: raw) { return date }
            if let date = isoPlain.date(from: raw) { return date }
            if assumeUTCWhenZoneOmitted {
                if let date = isoFractional.date(from: raw + "Z") { return date }
                if let date = isoPlain.date(from: raw + "Z") { return date }
                if let date = graphMicrosFormatter.date(from: raw) { return date }
                if let date = graphSecondsFormatter.date(from: raw) { return date }
            }
            return nil
        }
    }
}
