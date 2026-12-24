import Foundation

/// Direct Workers AI REST inference. Audio is sent only when a complete spoken command is
/// detected, and never forwarded to another provider. The key stays in the Authorization header.
struct CloudflareTranscription: Sendable {
    let endpoint: URL
    let language: String

    init?(accountID: String, language: String) {
        let id = accountID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard id.utf8.count == 32, id.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }),
              let url = URL(string: "https://api.cloudflare.com/client/v4/accounts/\(id)/ai/run/@cf/openai/whisper-large-v3-turbo") else { return nil }
        endpoint = url
        self.language = language == "en" ? "en" : "ar"
    }

    func request(wav: Data, apiKey: String) throws -> URLRequest {
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload: [String: Any] = [
            "audio": wav.base64EncodedString(),
            "task": "transcribe", "language": language,
            "condition_on_previous_text": false, "beam_size": 5
        ]
        // Context, not example commands: avoid inducing an action in silence.
        if language == "ar" {
            payload["initial_prompt"] = "الكلام بالعربية الفصحى واللهجات العربية المختلفة. أسماء الأشخاص والأماكن والتطبيقات والأرقام والكلمات الأجنبية كما نُطقت."
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        return request
    }

    /// Arabic commands may contain Latin app names and numbers, but unrelated
    /// alphabetic scripts should not become executable commands in Arabic mode.
    func accepts(_ text: String) -> Bool {
        guard language == "ar" else { return true }
        return text.unicodeScalars.allSatisfy { scalar in
            guard CharacterSet.letters.contains(scalar) else { return true }
            switch scalar.value {
            case 0x0041...0x005A, 0x0061...0x007A, 0x00C0...0x024F, 0x1E00...0x1EFF,
                 0x0600...0x06FF, 0x0750...0x077F, 0x0870...0x089F, 0x08A0...0x08FF,
                 0xFB50...0xFDFF, 0xFE70...0xFEFF: return true
            default: return false
            }
        }
    }

    static func text(from data: Data) throws -> String {
        struct Reply: Decodable {
            struct Result: Decodable { let text: String }
            let success: Bool
            let result: Result?
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data), reply.success,
              let result = reply.result else { throw OpenRouterSpeechRecognizer.Failure.cloudflareInvalidReply }
        return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Never carry an Authorization header or audio to an HTTP redirect destination.
final class CloudflareNoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? { nil }
}
