import Foundation

enum KeyProvider: String, CaseIterable {
    case openRouter = "OpenRouter"
    case soniox = "Soniox"
    case cloudflare = "Cloudflare"
    case deepgram = "Deepgram"

    var account: SecretStore.Name {
        switch self {
        case .openRouter: .openrouter
        case .soniox: .soniox
        case .cloudflare: .cloudflare
        case .deepgram: .deepgram
        }
    }

    var dashboard: URL {
        switch self {
        case .openRouter: URL(string: "https://openrouter.ai/settings/keys")!
        case .soniox: URL(string: "https://console.soniox.com/")!
        case .cloudflare: URL(string: "https://dash.cloudflare.com/")!
        case .deepgram: URL(string: "https://console.deepgram.com/")!
        }
    }

    static func cleaned(_ input: String) -> String? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.utf8.allSatisfy({ (33...126).contains($0) }) else { return nil }
        return value
    }

    func request(key: String) -> URLRequest {
        if self == .cloudflare {
            let endpoint = CloudflareSettings.endpoint ?? URL(string: "https://api.cloudflare.com/")!
            var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
            request.httpMethod = "POST"
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONSerialization.data(withJSONObject: [
                "model": CloudflareSettings.model, "messages": [["role": "user", "content": "Reply OK"]],
                "max_completion_tokens": 16, "stream": false, "store": false,
                "chat_template_kwargs": ["enable_thinking": false]
            ])
            return request
        }
        if self == .deepgram {
            var request = URLRequest(url: URL(string: "https://api.deepgram.com/v1/auth/token")!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
            request.setValue("Token \(key)", forHTTPHeaderField: "Authorization")
            return request
        }
        let endpoint = self == .openRouter ? "https://openrouter.ai/api/v1/key" : "https://api.soniox.com/v1/models"
        var request = URLRequest(url: URL(string: endpoint)!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        return request
    }

    enum Check: Equatable {
        case accepted, rejected, limited, unavailable, offline

        var message: String {
            switch self {
            case .accepted: "Connection successful. Key accepted."
            case .rejected: "Access denied. Check the key and its permissions."
            case .limited: "Too many requests. Try again later."
            case .unavailable: "Couldn’t verify this key. Try again later."
            case .offline: "Couldn’t connect. Check your internet connection."
            }
        }
    }

    func result(status: Int, data: Data) -> Check {
        switch status {
        case 401, 403: return .rejected
        case 429: return .limited
        case 200:
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let valid: Bool
            switch self {
            case .openRouter: valid = json?["data"] is [String: Any]
            case .soniox: valid = json?["models"] is [[String: Any]]
            case .cloudflare: valid = !(json?["choices"] as? [[String: Any]] ?? []).isEmpty
            case .deepgram: valid = json?.isEmpty == false && json?["err_code"] == nil && json?["error"] == nil
            }
            return valid ? .accepted : .unavailable
        default: return .unavailable
        }
    }

    func check(key: String) async -> Check {
        guard self != .cloudflare || CloudflareSettings.endpoint != nil else { return .rejected }
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        do {
            let (data, response) = try await session.data(for: request(key: key), delegate: NoRedirects())
            guard let http = response as? HTTPURLResponse else { return .unavailable }
            return result(status: http.statusCode, data: data)
        } catch {
            return .offline
        }
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        nil
    }
}
