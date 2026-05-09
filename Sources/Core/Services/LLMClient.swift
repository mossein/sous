import Foundation

actor LLMClient {
    static let shared = LLMClient()

    enum LLMError: LocalizedError {
        case missingAPIKey
        case http(Int, String)
        case decode(String)

        var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                return "Set your xAI Grok API key in Settings."
            case .http(let code, let body):
                return "Grok HTTP \(code): \(body.prefix(300))"
            case .decode(let s):
                return "Could not decode Grok response: \(s.prefix(300))"
            }
        }
    }

    private let endpoint = URL(string: "https://api.x.ai/v1/chat/completions")!

    func complete(system: String, user: String, temperature: Double = 0.3) async throws -> String {
        let key = await MainActor.run { AppSettings.shared.xaiAPIKey }
        let model = await MainActor.run { AppSettings.shared.grokModel }
        guard !key.isEmpty else { throw LLMError.missingAPIKey }

        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 60

        let body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ],
            "temperature": temperature
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw LLMError.http(-1, "no HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw LLMError.http(http.statusCode, text)
        }

        struct R: Decodable {
            struct C: Decodable {
                struct M: Decodable { let content: String }
                let message: M
            }
            let choices: [C]
        }
        do {
            let parsed = try JSONDecoder().decode(R.self, from: data)
            return parsed.choices.first?.message.content ?? ""
        } catch {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw LLMError.decode(text)
        }
    }
}
