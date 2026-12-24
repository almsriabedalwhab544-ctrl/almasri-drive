import ActionModels
import Foundation
import SonioxSpeech
import Speech

extension ActionPreset {
    var title: String {
        switch self {
        case .deepSeek: "DeepSeek V4.1 Flash"
        case .terra: "GPT-6.1 Terra"
        case .gemini: "Gemini 3.5 Flash"
        case .opus: "Claude Opus 5.5"
        }
    }
}

extension OpenRouterRouting {
    var title: String {
        switch self {
        case .recommended: "Recommended"
        case .ultrafast: "Ultra Fast"
        case .latency: "Fastest response"
        case .throughput: "Fastest generation"
        case .price: "Cheapest"
        }
    }
}

enum ActionChoice: Equatable, RawRepresentable {
    case automatic
    case model(String)

    static let cloudflareID = "cloudflare/gemma-4-26b-a4b-it"
    var isCloudflare: Bool { rawValue == Self.cloudflareID }

    var primaryID: String {
        self == .automatic ? ActionPreset.deepSeek.rawValue : rawValue
    }

    init?(rawValue: String) {
        switch rawValue {
        case "automatic": self = .automatic
        case "deepSeek": self = .model(ActionPreset.deepSeek.rawValue)
        case "terra": self = .model(ActionPreset.terra.rawValue)
        case "gemini": self = .model(ActionPreset.gemini.rawValue)
        case "opus": self = .model(ActionPreset.opus.rawValue)
        default:
            guard rawValue.contains("/") else { return nil }
            self = .model(rawValue)
        }
    }

    var rawValue: String {
        switch self {
        case .automatic: "automatic"
        case .model(let id): id
        }
    }
}

struct SpeechLanguage: RawRepresentable, Hashable {
    let rawValue: String

    init?(rawValue: String) {
        let normalized = rawValue.replacingOccurrences(of: "_", with: "-")
        let primary = normalized.split(separator: "-").first?.lowercased()
        guard primary == "ar" || primary == "en", !normalized.isEmpty else { return nil }
        self.rawValue = normalized
    }

    var isArabic: Bool { rawValue.lowercased().split(separator: "-").first == "ar" }
    var title: String {
        let language = Locale(identifier: isArabic ? "ar" : "en")
        return language.localizedString(forIdentifier: rawValue) ?? rawValue
    }

    var sonioxHints: [String] { [isArabic ? "ar" : "en"] }

    static let arabic = SpeechLanguage(rawValue: "ar-SA")!
    static let english = SpeechLanguage(rawValue: "en-US")!
    static let jordanian = SpeechLanguage(rawValue: "ar-JO")!
    static var novaCases: [SpeechLanguage] {
        choices(localeIDs: ["ar", "ar-AE", "ar-SA", "ar-QA", "ar-KW", "ar-SY", "ar-LB", "ar-PS", "ar-JO", "ar-EG", "ar-SD", "ar-TD", "ar-MA", "ar-DZ", "ar-TN", "ar-IQ", "ar-IR", "en", "en-US", "en-GB", "en-AU", "en-IN", "en-NZ", "en-CA"])
    }

    static func choices(localeIDs: [String]) -> [SpeechLanguage] {
        let choices = Set(localeIDs.compactMap { SpeechLanguage(rawValue: $0) })
        return choices.sorted { a, b in
            if a.isArabic != b.isArabic { return a.isArabic }
            return a.rawValue < b.rawValue
        }
    }

    static var allCases: [SpeechLanguage] {
        let available = choices(localeIDs: SFSpeechRecognizer.supportedLocales().map(\.identifier))
        var result = available
        if !result.contains(where: \.isArabic) { result.insert(arabic, at: 0) }
        if !result.contains(where: { !$0.isArabic }) { result.append(english) }
        return result
    }

    static func preferred(from choices: [SpeechLanguage]) -> SpeechLanguage {
        choices.first { $0.rawValue.caseInsensitiveCompare("ar-JO") == .orderedSame }
        ?? choices.first { $0.rawValue.caseInsensitiveCompare("ar-SA") == .orderedSame }
        ?? choices.first(where: \.isArabic)
        ?? .arabic
    }

    static var defaultLanguage: SpeechLanguage { preferred(from: allCases) }

    static func restored(_ rawValue: String?) -> SpeechLanguage {
        if let rawValue, let saved = SpeechLanguage(rawValue: rawValue), (allCases.contains(saved) || novaCases.contains(saved)) {
            return saved
        }
        return defaultLanguage
    }
}

enum VoiceChoice: Hashable, RawRepresentable {
    case automatic, soniox, apple, cloudflareWhisper, cloudflareNova, deepgramNova
    case openRouter(OpenRouterSpeechRecognizer.Model)

    init?(rawValue: String) {
        switch rawValue {
        case "automatic": self = .automatic
        case "soniox": self = .soniox
        case "apple": self = .apple
        case "cloudflare-whisper": self = .cloudflareWhisper
        case "cloudflare-nova": self = .cloudflareNova
        case "deepgram-nova": self = .deepgramNova
        default:
            guard let model = OpenRouterSpeechRecognizer.Model(rawValue: rawValue) else { return nil }
            self = .openRouter(model)
        }
    }

    var rawValue: String {
        switch self {
        case .automatic: "automatic"
        case .soniox: "soniox"
        case .apple: "apple"
        case .cloudflareWhisper: "cloudflare-whisper"
        case .cloudflareNova: "cloudflare-nova"
        case .deepgramNova: "deepgram-nova"
        case .openRouter(let model): model.rawValue
        }
    }

    var usesNovaLanguageList: Bool { self == .cloudflareNova || self == .deepgramNova }

    var title: String {
        switch self {
        case .automatic: "Automatic"
        case .soniox: "Soniox Realtime"
        case .apple: "Apple Speech"
        case .cloudflareWhisper: "Cloudflare · Whisper Turbo"
        case .cloudflareNova: "Cloudflare · Nova-3"
        case .deepgramNova: "Deepgram · Nova-3"
        case .openRouter(.scribeLive): "Scribe v3 Live"
        case .openRouter(.scribeRealtime): "Scribe v2 Realtime"
        case .openRouter(.whisperTurbo): "Whisper v3 Turbo"
        case .openRouter(.transcribeMini): "GPT-4o Mini Transcribe"
        case .openRouter(.nova): "Nova-3"
        case .openRouter(.scribe): "Scribe v2"
        }
    }
}
