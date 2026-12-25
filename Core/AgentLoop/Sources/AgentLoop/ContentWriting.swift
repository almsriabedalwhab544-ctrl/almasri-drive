import StardiveProtocol

/// Deterministic sending limits for authored text, outside the model.
///
/// A request to author text ("اكتبلي منشور...", "صغلي رد احترافي") never authorizes pressing a
/// send, post, share or publish control, or the keyboard's sending Return key. Only an explicit
/// send request in the same instruction allows one such action, and then at most once.
enum ContentWriting {
    /// What a send-like action would do, or nil when the action is not a send or publish control.
    static func sendKind(of action: Action, in observation: Observation) -> String? {
        switch action {
        case .enter:
            return RiskGate.risk(of: .enter, in: observation) == nil ? nil : "sending with Return"
        case .tap, .tapPoint, .longPress, .doubleTap:
            guard let point = observation.point(of: action) else { return nil }
            for element in observation.elements(atX: point.x, y: point.y) {
                // Keys, text fields and switches never send by being tapped.
                if element.isKey || element.isTextInput || element.isToggle { continue }
                let labelWords = RiskGate.words(in: element.label).map(fold)
                if labelWords.count <= RiskGate.longestControlName, namesSending(labelWords) {
                    return "tapping \(element.label.isEmpty ? element.identifier : element.label)"
                }
                if namesSending(RiskGate.words(in: element.identifier).map(fold)) {
                    return "tapping \(element.label.isEmpty ? element.identifier : element.label)"
                }
            }
            return nil
        default:
            return nil
        }
    }

    private static let sendingWords: Set<String> = [
        "send", "sends", "post", "tweet", "publish", "submit", "share",
        "ارسال", "ارسل", "ترسل", "ابعث", "ابعت", "انشر", "نشر", "تغريد", "غرد", "شارك", "مشاركه",
    ]

    /// Words that mark a control as opening or editing content rather than committing it,
    /// such as "Compose post", "New post" or "إنشاء منشور".
    private static let composerWords: Set<String> = [
        "compose", "new", "create", "add", "edit", "draft", "write", "open", "cancel", "close", "back",
        "جديد", "جديده", "انشا", "انشاء", "اضافه", "اضف", "اكتب", "تحرير", "حرر", "مسوده", "الغاء", "رجوع", "فتح",
    ]

    private static func namesSending(_ words: [String]) -> Bool {
        guard !words.isEmpty, !words.contains(where: { composerWords.contains($0) }) else { return false }
        return words.contains { sendingWords.contains($0) }
    }

    private static func fold(_ token: String) -> String {
        var result = ""
        for scalar in token.lowercased().unicodeScalars {
            let value = scalar.value
            if (0x064B...0x065F).contains(value) || value == 0x0670 || value == 0x0640 { continue }
            let character = Character(String(scalar))
            switch character {
            case "أ", "إ", "آ", "ٱ": result.append("ا")
            case "ة": result.append("ه")
            case "ى": result.append("ي")
            case "ؤ": result.append("و")
            case "ئ": result.append("ي")
            default: result.append(character)
            }
        }
        return result
    }
}
