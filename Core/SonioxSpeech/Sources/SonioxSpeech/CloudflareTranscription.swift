import Foundation

/// Direct Workers AI REST inference. Audio is sent only when a complete spoken command is
/// detected, and never forwarded to another provider. The key stays in the Authorization header.
struct CloudflareTranscription: Sendable {
    let endpoint: URL
    let language: String
    let nova: Bool
    let isDeepgram: Bool
    private static let arabicDialects = ["ar", "ar-AE", "ar-SA", "ar-QA", "ar-KW", "ar-SY", "ar-LB", "ar-PS", "ar-JO", "ar-EG", "ar-SD", "ar-TD", "ar-MA", "ar-DZ", "ar-TN", "ar-IQ", "ar-IR"]
    private static let englishDialects = ["en", "en-US", "en-GB", "en-AU", "en-IN", "en-NZ", "en-CA"]

    init?(accountID: String, language: String, nova: Bool = false) {
        let id = accountID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard id.utf8.count == 32, id.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }),
              let url = URL(string: "https://api.cloudflare.com/client/v4/accounts/\(id)/ai/run/\(nova ? "@cf/deepgram/nova-3" : "@cf/openai/whisper-large-v3-turbo")") else { return nil }
        endpoint = url
        self.nova = nova
        self.isDeepgram = false
        let primary = language.lowercased().split(separator: "-").first == "en" ? "en" : "ar"
        self.language = nova ? ((Self.arabicDialects + Self.englishDialects).first { $0.caseInsensitiveCompare(language) == .orderedSame } ?? primary) : primary
    }

    init(deepgramLanguage: String) {
        endpoint = URL(string: "https://api.deepgram.com/v1/listen")!
        nova = true
        isDeepgram = true
        let primary = deepgramLanguage.lowercased().split(separator: "-").first == "en" ? "en" : "ar"
        language = (Self.arabicDialects + Self.englishDialects).first { $0.caseInsensitiveCompare(deepgramLanguage) == .orderedSame } ?? primary
    }

    var isArabic: Bool { language == "ar" || language.hasPrefix("ar-") }

    func request(wav: Data, apiKey: String, autoDetect: Bool = false) throws -> URLRequest {
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpMethod = "POST"
        request.setValue(isDeepgram ? "Token \(apiKey)" : "Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        if nova {
            // Workers AI's binary REST endpoint accepts containerized audio
            // and model settings in the query, not a Whisper JSON body.
            var url = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
            // First use a single language hint. If the provider rejects Arabic,
            // the documented same-model language detection path can be tried once.
            if isDeepgram {
                url.queryItems = [.init(name: "model", value: "nova-3"), .init(name: "language", value: language)]
            } else {
                url.queryItems = autoDetect
                    ? [.init(name: "detect_language", value: "true")]
                    : [.init(name: "language", value: language)]
            }
            request.url = url.url
            request.setValue("audio/wav", forHTTPHeaderField: "Content-Type")
            request.httpBody = wav
            return request
        }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: Any] = [
            "audio": wav.base64EncodedString(),
            "task": "transcribe", "language": language,
            "condition_on_previous_text": false, "beam_size": 5,
            "vad_filter": true, "no_speech_threshold": 0.4, "log_prob_threshold": -0.7
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        return request
    }

    /// A result from automatic detection must contain real Arabic letters
    /// before it can be considered for execution in an Arabic session.
    static func containsArabicLetters(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            CharacterSet.letters.contains(scalar) && ((0x0600...0x06FF).contains(scalar.value) ||
                (0x0750...0x077F).contains(scalar.value) || (0x08A0...0x08FF).contains(scalar.value))
        }
    }

    /// Read only provider-defined error fields; never expose raw bodies or credentials.
    static func errorDetail(from data: Data, secrets: [String]) -> String? {
        guard let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let details = (payload["errors"] as? [[String: Any]])?.first ?? payload
        let code = (details["code"] as? NSNumber)?.stringValue
            ?? details["code"] as? String ?? details["err_code"] as? String
        let message = details["message"] as? String ?? details["err_msg"] as? String
            ?? details["error"] as? String
        let parts = [code, message].compactMap { $0 }.filter { !$0.isEmpty }
        guard !parts.isEmpty else { return nil }
        var safe = parts.joined(separator: ": ")
        for secret in secrets where !secret.isEmpty {
            safe = safe.replacingOccurrences(of: secret, with: "[redacted]", options: .caseInsensitive)
        }
        safe = safe.replacingOccurrences(of: #"(?i)(?:bearer|token)\s+[^\s,;]+"#, with: "[redacted]", options: .regularExpression)
        safe = safe.replacingOccurrences(of: #"[A-Za-z0-9_+/=-]{48,}"#, with: "[redacted]", options: .regularExpression)
        safe = safe.components(separatedBy: CharacterSet.controlCharacters).joined(separator: " ")
        return String(safe.prefix(240)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Arabic commands may contain Latin app names and numbers, but unrelated
    /// alphabetic scripts should not become executable commands in Arabic mode.
    func accepts(_ text: String) -> Bool {
        guard language == "ar" || language.hasPrefix("ar-") else { return true }
        let normalized = text.unicodeScalars.filter { CharacterSet.letters.contains($0) || CharacterSet.whitespaces.contains($0) }
        let phrase = String(String.UnicodeScalarView(normalized)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if ["اشتركوا في القناة", "ترجمة نانسي قنقر", "شكرا للمشاهدة", "شكراً للمشاهدة"].contains(phrase) { return false }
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

    /// Accept direct Deepgram responses and Workers AI's standard envelope.
    /// Nil means uncertain speech and must never be forwarded as a command.
    static func novaText(from data: Data) throws -> String? {
        struct Results: Decodable {
            struct Channel: Decodable {
                struct Alternative: Decodable {
                    let transcript: String
                    let confidence: Double?
                    struct Word: Decodable { let confidence: Double? }
                    let words: [Word]?
                }
                let alternatives: [Alternative]
            }
            let channels: [Channel]
        }
        struct Response: Decodable { let results: Results }
        struct Envelope: Decodable { let success: Bool; let result: Response? }
        let result: Response
        if let envelope = try? JSONDecoder().decode(Envelope.self, from: data) {
            guard envelope.success, let response = envelope.result else { throw OpenRouterSpeechRecognizer.Failure.cloudflareInvalidReply }
            result = response
        } else {
            guard let response = try? JSONDecoder().decode(Response.self, from: data) else { throw OpenRouterSpeechRecognizer.Failure.cloudflareInvalidReply }
            result = response
        }
        guard let alternative = result.results.channels.first?.alternatives.first else { return "" }
        let text = alternative.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return "" }
        guard let confidence = alternative.confidence, confidence.isFinite, confidence >= 0.72, confidence <= 1 else { return nil }
        if let words = alternative.words, !words.isEmpty {
            // A confident overall average can hide a garbled command verb.
            let confidences = words.compactMap(\.confidence)
            if let first = words.first?.confidence, !first.isFinite || first < 0.55 || first > 1 { return nil }
            if confidences.contains(where: { !$0.isFinite || $0 < 0.35 || $0 > 1 }) { return nil }
        }
        return text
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
