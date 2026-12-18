import Foundation
import os

/// Minimal OpenRouter chat client. Only text is sent; audio is transcribed on-device first.
struct OpenRouterClient {
    var apiKey: String
    private static let base = URL(string: "https://openrouter.ai/api/v1")!

    struct Message: Codable { let role: String; let content: String }

    struct ModelInfo: Identifiable, Decodable, Hashable {
        let id: String
        let name: String
        let context_length: Int?
        let pricing: Pricing?
        let reasoning: Reasoning?
        struct Pricing: Decodable, Hashable { let prompt: String?; let completion: String? }
        struct Reasoning: Decodable, Hashable { let mandatory: Bool?; let supported_efforts: [String]? }

        /// Price per million input tokens, in dollars.
        var promptPricePerMillion: Double? { pricing?.prompt.flatMap(Double.init).map { $0 * 1_000_000 } }
    }

    /// `fastest` asks for the least reasoning the model allows; use it where speed matters more than depth (dictation cleanup).
    func complete(model: String, messages: [Message], temperature: Double = 0.2, maxTokens: Int = 2048, timeout: TimeInterval = 20,
                  fastest: Bool = false) async throws -> String {
        var req = URLRequest(url: Self.base.appendingPathComponent("chat/completions"), timeoutInterval: timeout)
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("https://github.com/wissamyah/parley", forHTTPHeaderField: "HTTP-Referer")
        req.setValue("Parley", forHTTPHeaderField: "X-Title")
        var body: [String: Any] = [
            "model": model,
            "messages": messages.map { ["role": $0.role, "content": $0.content] },
            "temperature": temperature,
            "max_tokens": maxTokens,
            "provider": ["sort": "latency"],
        ]
        if let reasoning = Self.reasoning(for: model, fastest: fastest) { body["reasoning"] = reasoning }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw APIError.http(status, Self.errorMessage(data)) }

        struct Response: Decodable {
            struct Choice: Decodable { struct Msg: Decodable { let content: String? }; let message: Msg }
            let choices: [Choice]
        }
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        guard let text = decoded.choices.first?.message.content else { throw APIError.empty }
        return text
    }

    /// Checks the key and returns remaining credit if OpenRouter reports it.
    func verifyKey() async throws -> Double? {
        var req = URLRequest(url: Self.base.appendingPathComponent("key"), timeoutInterval: 10)
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw APIError.http(status, Self.errorMessage(data)) }
        struct KeyInfo: Decodable { struct D: Decodable { let limit_remaining: Double? }; let data: D }
        return (try? JSONDecoder().decode(KeyInfo.self, from: data))?.data.limit_remaining
    }

    static func listModels() async throws -> [ModelInfo] {
        let (data, _) = try await URLSession.shared.data(from: base.appendingPathComponent("models"))
        struct List: Decodable { let data: [ModelInfo] }
        let models = try JSONDecoder().decode(List.self, from: data).data.sorted { $0.name < $1.name }
        catalog.withLock { $0 = Dictionary(models.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }) }
        return models
    }

    // MARK: Speed

    /// What OpenRouter says each model supports, filled by `listModels()`. Empty until the first fetch.
    private static let catalog = OSAllocatedUnfairLock<[String: ModelInfo]>(initialState: [:])

    /// Fetches the model list once so `reasoning(for:fastest:)` knows each model's lowest effort.
    static func loadCatalogIfNeeded() async {
        guard catalog.withLock({ $0.isEmpty }) else { return }
        _ = try? await listModels()
    }

    /// Opens the connection to OpenRouter ahead of the request, so the TLS handshake happens while the user is still speaking.
    static func prewarm() {
        var req = URLRequest(url: base.appendingPathComponent("models"), timeoutInterval: 5)
        req.httpMethod = "HEAD"
        Task.detached(priority: .utility) {
            // If the model list never loaded (offline at launch), fetching it warms the connection just as well.
            if catalog.withLock({ $0.isEmpty }) { await loadCatalogIfNeeded() }
            else { _ = try? await URLSession.shared.data(for: req) }
        }
    }

    /// The `reasoning` field to send. Thinking tokens are generated before the answer, so they add directly to the wait.
    static func reasoning(for model: String, fastest: Bool) -> [String: Any]? {
        let standard: [String: Any] = ["effort": "low", "exclude": true]
        guard fastest else { return standard }
        // Unknown model (list not fetched yet, or a custom id): keep the standard request.
        guard let info = catalog.withLock({ $0[model] }) else { return standard }
        guard let r = info.reasoning else { return nil } // not a reasoning model
        if r.mandatory != true { return ["effort": "none", "exclude": true] }
        let order = ["minimal", "low", "medium", "high", "xhigh", "max"]
        let lowest = order.first { r.supported_efforts?.contains($0) == true } ?? "low"
        return ["effort": lowest, "exclude": true]
    }

    private static func errorMessage(_ data: Data) -> String {
        struct E: Decodable { struct Inner: Decodable { let message: String }; let error: Inner }
        return (try? JSONDecoder().decode(E.self, from: data))?.error.message ?? String(data: data, encoding: .utf8) ?? ""
    }

    enum APIError: LocalizedError {
        case http(Int, String), empty, noKey
        var errorDescription: String? {
            switch self {
            case .http(401, _): "OpenRouter rejected the API key."
            case .http(402, _): "OpenRouter account is out of credits."
            case .http(let code, let msg): "OpenRouter error \(code): \(msg.prefix(140))"
            case .empty: "OpenRouter returned an empty reply."
            case .noKey: "Add your OpenRouter API key in Settings."
            }
        }
    }
}
