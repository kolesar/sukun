import Foundation

// MARK: - Local OpenAI-Compatible Coach Mode & Configuration

/// Controls how Sukun chooses its Break Coach backend.
public enum LocalAICoachMode: String, CaseIterable, Codable, Hashable, Sendable {
    /// Tries Apple on-device FoundationModels first, then local OpenAI-compatible servers
    /// (`127.0.0.1:11434` Ollama / `127.0.0.1:1234` LM Studio / custom), then Guided Coach fallback.
    case auto
    /// Uses Apple on-device FoundationModels only, falling back directly to Guided Coach.
    case appleIntelligenceOnly
    /// Uses a local OpenAI-compatible endpoint (Ollama / LM Studio / llama.cpp), falling back to Guided Coach.
    case localOpenAIOnly
    /// Always uses the deterministic offline Guided Coach without invoking any LLM.
    case guidedOnly

    public var displayName: String {
        switch self {
        case .auto: return "Auto (Apple Intelligence → Local AI → Guided)"
        case .appleIntelligenceOnly: return "Apple Intelligence only"
        case .localOpenAIOnly: return "Local OpenAI-compatible (Ollama / LM Studio)"
        case .guidedOnly: return "Guided Coach (offline deterministic)"
        }
    }

    public var localizationKey: String {
        switch self {
        case .auto: return "coach.modeAuto"
        case .appleIntelligenceOnly: return "coach.modeAppleOnly"
        case .localOpenAIOnly: return "coach.modeLocalOpenAI"
        case .guidedOnly: return "coach.modeGuidedOnly"
        }
    }
}

/// Snapshot of user preferences controlling local AI coach discovery and execution.
public struct LocalAICoachConfig: Equatable, Sendable {
    public let mode: LocalAICoachMode
    public let customEndpointURL: String
    public let preferredModel: String

    public init(
        mode: LocalAICoachMode = .auto,
        customEndpointURL: String = "",
        preferredModel: String = ""
    ) {
        self.mode = mode
        self.customEndpointURL = customEndpointURL
        self.preferredModel = preferredModel
    }
}

/// Describes a discovered local OpenAI-compatible server and its selected chat model.
public struct LocalAIDiscoveredServer: Equatable, Sendable {
    public let providerName: String
    public let baseURL: URL
    public let modelID: String
    public let availableModels: [String]

    public init(providerName: String, baseURL: URL, modelID: String, availableModels: [String]) {
        self.providerName = providerName
        self.baseURL = baseURL
        self.modelID = modelID
        self.availableModels = availableModels
    }

    public var displayLabel: String {
        "\(providerName) · \(modelID)"
    }
}

// MARK: - Testable HTTP Transport Abstraction

public protocol LocalAIHTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionLocalAITransport: LocalAIHTTPTransport {
    public init() {}

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        return (data, http)
    }
}

// MARK: - Local OpenAI-Compatible Auto-Discovery & Inference Client

/// Discovers and queries local OpenAI-compatible LLM servers (Ollama, LM Studio, llama.cpp)
/// strictly on loopback (`127.0.0.1`) or an explicitly user-configured endpoint.
public actor LocalAICoachClient {
    public static let defaultOllamaURL = URL(string: "http://127.0.0.1:11434/v1")!
    public static let defaultLMStudioURL = URL(string: "http://127.0.0.1:1234/v1")!

    private let transport: any LocalAIHTTPTransport
    private let cacheTTLSeconds: TimeInterval
    private var cachedConfig: LocalAICoachConfig?
    private var cachedResult: LocalAIDiscoveredServer?
    private var lastDiscoveryDate: Date?

    public init(
        transport: any LocalAIHTTPTransport = URLSessionLocalAITransport(),
        cacheTTLSeconds: TimeInterval = 30
    ) {
        self.transport = transport
        self.cacheTTLSeconds = cacheTTLSeconds
    }

    /// Discovers a reachable local OpenAI-compatible server with at least one usable chat model.
    /// Results are cached for 30 seconds unless `forceRefresh` is true or `config` changes.
    public func discover(
        config: LocalAICoachConfig,
        forceRefresh: Bool = false,
        now: Date = Date()
    ) async -> LocalAIDiscoveredServer? {
        if !forceRefresh,
           cachedConfig == config,
           let lastDiscoveryDate,
           now.timeIntervalSince(lastDiscoveryDate) < cacheTTLSeconds {
            return cachedResult
        }

        let candidates = Self.candidateEndpoints(customEndpoint: config.customEndpointURL)
        var discovered: LocalAIDiscoveredServer?

        for candidate in candidates {
            if let models = await fetchModelIDs(baseURL: candidate.url),
               let picked = Self.selectBestChatModel(from: models, preferred: config.preferredModel) {
                discovered = LocalAIDiscoveredServer(
                    providerName: candidate.providerName,
                    baseURL: candidate.url,
                    modelID: picked,
                    availableModels: models
                )
                break
            }
        }

        cachedConfig = config
        cachedResult = discovered
        lastDiscoveryDate = now
        return discovered
    }

    public func invalidateCache() {
        cachedConfig = nil
        cachedResult = nil
        lastDiscoveryDate = nil
    }

    // MARK: - Model Filtering & Endpoint Normalization (Pure & Unit-Testable)

    /// Normalizes a user-entered URL into a `/v1` OpenAI-compatible base URL, rejecting invalid schemes.
    public static func normalizedBaseURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lowered = trimmed.lowercased()
        let withScheme: String
        if lowered.hasPrefix("http://") || lowered.hasPrefix("https://") {
            withScheme = trimmed
        } else if trimmed.contains("://") {
            return nil
        } else {
            withScheme = "http://\(trimmed)"
        }
        guard var components = URLComponents(string: withScheme),
              let scheme = components.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = components.host, !host.isEmpty else {
            return nil
        }

        var path = components.path
        while path.hasSuffix("/") {
            path.removeLast()
        }
        if path.hasSuffix("/chat/completions") {
            path = String(path.dropLast("/chat/completions".count))
        } else if path.hasSuffix("/models") {
            path = String(path.dropLast("/models".count))
        }
        if !path.hasSuffix("/v1") {
            path = path.isEmpty ? "/v1" : "\(path)/v1"
        }
        components.path = path
        return components.url
    }

    /// Ordered loopback probe targets: custom endpoint (if configured) → Ollama → LM Studio.
    public static func candidateEndpoints(customEndpoint: String) -> [(providerName: String, url: URL)] {
        var list: [(String, URL)] = []
        if let custom = normalizedBaseURL(from: customEndpoint) {
            let label = inferredProviderName(for: custom)
            list.append((label, custom))
        }
        if !list.contains(where: { $0.1 == defaultOllamaURL }) {
            list.append(("Ollama", defaultOllamaURL))
        }
        if !list.contains(where: { $0.1 == defaultLMStudioURL }) {
            list.append(("LM Studio", defaultLMStudioURL))
        }
        return list
    }

    private static func inferredProviderName(for url: URL) -> String {
        switch url.port {
        case 11434: return "Ollama"
        case 1234: return "LM Studio"
        default: return "Local OpenAI"
        }
    }

    /// Filters out embedding, reranker, audio, and image-generation models, then selects either
    /// the user's preferred model or the best compact conversational chat model.
    public static func selectBestChatModel(from rawIDs: [String], preferred: String = "") -> String? {
        let cleaned = rawIDs
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && isLikelyChatModel($0) }
        guard !cleaned.isEmpty else { return nil }

        let trimmedPreferred = preferred.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedPreferred.isEmpty {
            if let exact = cleaned.first(where: { $0.caseInsensitiveCompare(trimmedPreferred) == .orderedSame }) {
                return exact
            }
            if let prefixed = cleaned.first(where: { $0.lowercased().hasPrefix(trimmedPreferred.lowercased()) }) {
                return prefixed
            }
        }

        // Prefer fast, compact chat models well-suited for crisp <45-word ergonomic guidance.
        let preferenceOrder = [
            "llama3.2", "qwen2.5", "qwen3", "gemma3", "gemma2",
            "phi4", "phi3", "ministral", "mistral", "llama3.1", "llama3", "smollm"
        ]
        for family in preferenceOrder {
            if let match = cleaned.first(where: { $0.lowercased().contains(family) }) {
                return match
            }
        }
        return cleaned.first
    }

    /// Rejects non-chat models (embeddings, rerankers, speech/audio, image generators, moderation).
    public static func isLikelyChatModel(_ modelID: String) -> Bool {
        let lower = modelID.lowercased()
        let blockedSubstrings = [
            "embed", "embedding", "nomic-embed", "mxbai-embed", "bge-", "e5-",
            "rerank", "whisper", "tts", "kokoro", "bark",
            "stable-diffusion", "sdxl", "flux", "dall-e", "midjourney",
            "moderation", "omni-moderation", "clip", "siglip"
        ]
        return !blockedSubstrings.contains(where: { lower.contains($0) })
    }

    // MARK: - OpenAI-Compatible API Calls

    private struct ModelsListResponse: Decodable {
        struct ModelEntry: Decodable {
            let id: String
        }
        let data: [ModelEntry]
    }

    private struct ChatCompletionRequest: Encodable {
        struct Message: Encodable {
            let role: String
            let content: String
        }
        let model: String
        let messages: [Message]
        let temperature: Double
        let max_tokens: Int
        let stream: Bool
    }

    private struct ChatCompletionResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable {
                let content: String?
            }
            let message: Message
        }
        let choices: [Choice]
    }

    private func fetchModelIDs(baseURL: URL) async -> [String]? {
        let url = baseURL.appendingPathComponent("models")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 2.0
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, http) = try await transport.send(request)
            guard (200..<300).contains(http.statusCode) else { return nil }
            let decoded = try JSONDecoder().decode(ModelsListResponse.self, from: data)
            let ids = decoded.data.map(\.id)
            return ids.isEmpty ? nil : ids
        } catch {
            return nil
        }
    }

    public func chatCompletion(
        server: LocalAIDiscoveredServer,
        systemPrompt: String,
        userPrompt: String,
        temperature: Double = 0.35,
        maxTokens: Int = 180
    ) async -> String? {
        let url = server.baseURL.appendingPathComponent("chat/completions")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 12.0
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let payload = ChatCompletionRequest(
            model: server.modelID,
            messages: [
                .init(role: "system", content: systemPrompt),
                .init(role: "user", content: userPrompt)
            ],
            temperature: temperature,
            max_tokens: maxTokens,
            stream: false
        )
        guard let body = try? JSONEncoder().encode(payload) else { return nil }
        request.httpBody = body

        do {
            let (data, http) = try await transport.send(request)
            guard (200..<300).contains(http.statusCode) else { return nil }
            let decoded = try JSONDecoder().decode(ChatCompletionResponse.self, from: data)
            let raw = decoded.choices.first?.message.content?.trimmingCharacters(in: .whitespacesAndNewlines)
            return (raw?.isEmpty == false) ? raw : nil
        } catch {
            return nil
        }
    }

    /// Parses a JSON object (`exerciseId`, `coachingNote`, `focusCue`) from an LLM completion,
    /// tolerating optional Markdown code fences around the JSON payload.
    public static func parseBreakPrescriptionJSON(_ rawText: String) -> (exerciseId: String, coachingNote: String, focusCue: String)? {
        struct Payload: Decodable {
            let exerciseId: String
            let coachingNote: String
            let focusCue: String
        }

        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let startIdx = trimmed.firstIndex(of: "{"),
              let endIdx = trimmed.lastIndex(of: "}"),
              startIdx <= endIdx else {
            return nil
        }
        let jsonSlice = String(trimmed[startIdx...endIdx])
        guard let data = jsonSlice.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(Payload.self, from: data) else {
            return nil
        }
        let note = decoded.coachingNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let cue = decoded.focusCue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !decoded.exerciseId.isEmpty, !note.isEmpty, !cue.isEmpty else {
            return nil
        }
        return (decoded.exerciseId, note, cue)
    }
}
