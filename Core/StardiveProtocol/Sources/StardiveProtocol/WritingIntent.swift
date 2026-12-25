import Foundation

/// How an instruction asks for text: exact dictation, authoring new content, or neither.
///
/// The prompt uses this to tell the model which mode it is in. The loop uses it to enforce
/// that authored text is sent or published only when the instruction explicitly asks for it.
public struct WritingIntent: Equatable, Sendable {
    public enum Mode: Equatable, Sendable {
        /// Type the given words exactly, without rewriting, translating or completing them.
        case literal
        /// Author the requested text yourself, then type it into the intended field.
        case compose
    }

    public var mode: Mode
    /// The instruction explicitly asks to send, post or publish the result.
    public var asksToSend: Bool
    /// The instruction explicitly forbids sending or posting the result.
    public var forbidsSending: Bool

    /// Sending or publishing authored text is allowed only when explicitly requested and not forbidden.
    public var permitsSending: Bool { asksToSend && !forbidsSending }

    public init?(instruction: String) {
        let raw = instruction.precomposedStringWithCanonicalMapping
        let all = Self.tokens(raw)
        let compose = Self.isCompose(all)
        if Self.isLiteral(raw, tokens: all) {
            mode = .literal
        } else if compose {
            mode = .compose
        } else {
            return nil
        }
        let payloadFree = Self.tokens(Self.withoutPayload(raw))
        asksToSend = Self.mentionsSendRequest(payloadFree)
        forbidsSending = Self.mentionsForbiddenSend(all)
    }

    // MARK: - Normalisation

    /// Lower-case tokens with Arabic diacritics, tatweel and hamza/taa-marbuta variants folded.
    private static func tokens(_ text: String) -> [String] {
        var result: [String] = []
        var current = ""
        for scalar in text.lowercased().unicodeScalars {
            let value = scalar.value
            if (0x064B...0x065F).contains(value) || value == 0x0670 || value == 0x0640 { continue }
            let raw = Character(String(scalar))
            if raw == "'" || raw == "\u{2019}" || raw == "\u{2018}" { continue }
            let mapped: Character
            switch raw {
            case "أ", "إ", "آ", "ٱ": mapped = "ا"
            case "ة": mapped = "ه"
            case "ى": mapped = "ي"
            case "ؤ": mapped = "و"
            case "ئ": mapped = "ي"
            default: mapped = raw
            }
            if mapped.isLetter || mapped.isNumber {
                current.append(mapped)
            } else if !current.isEmpty {
                result.append(current)
                current = ""
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    private static func dropConjunction(_ token: String) -> String {
        guard token.count > 2, token.hasPrefix("و") || token.hasPrefix("ف") else { return token }
        return String(token.dropFirst())
    }

    private static func withoutArticle(_ token: String) -> String {
        if token.hasPrefix("ال"), token.count > 3 { return String(token.dropFirst(2)) }
        return token
    }

    private static func contains(_ tokens: [String], _ phrase: [String]) -> Bool {
        guard !phrase.isEmpty, tokens.count >= phrase.count else { return false }
        for start in 0...(tokens.count - phrase.count) where Array(tokens[start..<(start + phrase.count)]) == phrase {
            return true
        }
        return false
    }

    // MARK: - Literal dictation

    private static let writeCueTokens: Set<String> = [
        "اكتب", "اكتبي", "اكتبوا", "اكتبلي", "اكتبيلي", "اكتبلنا", "اكتبولي",
        "صغ", "صيغ", "صوغ", "صغلي", "صيغلي", "حرر", "حررلي", "انسخ", "انسخلي",
        "سجل", "دون", "write", "type", "draft", "compose", "copy",
    ]

    private static let colonWritingCues: Set<String> = [
        "اكتب", "اكتبي", "اكتبوا", "اكتبلي", "اكتبيلي", "اكتبلنا", "اكتبولي",
        "صغ", "صيغ", "صوغ", "صغلي", "صيغلي", "حرر", "حررلي", "انسخ", "انسخلي",
        "سجل", "دون", "write", "type", "draft", "compose", "copy",
    ]

    private static let topicPrepositions: Set<String> = [
        "عن", "حول", "بخصوص", "بشان", "بعنوان", "تحت", "موضوع", "في", "ل",
        "about", "on", "regarding", "re", "for", "to", "say", "saying", "says", "that",
    ]

    private static let literalTokens: Set<String> = [
        "verbatim", "literally", "copy", "حرفيا", "بالحرف", "انسخ", "انسخلي", "كوبي", "اكتبه", "اكتبها",
    ]

    private static let literalPhrases: [[String]] = [
        ["نفس", "النص"], ["النص", "التالي"], ["الجمله", "التاليه"], ["العباره", "التاليه"],
        ["الرساله", "التاليه"], ["زي", "ما", "هو"], ["زي", "ما", "هي"], ["بدون", "تعديل"],
        ["بدون", "تغيير"], ["لا", "تغير"], ["لا", "تعدل"], ["لا", "تصحح"], ["نفس", "الكلام"],
        ["as", "written"], ["word", "for", "word"], ["as", "is"], ["exactly", "as"],
        ["type", "exactly"], ["write", "exactly"], ["copy", "this"], ["copy", "the", "following"],
        ["type", "this"], ["type", "the", "following"], ["write", "this"], ["write", "the", "following"],
        ["following", "text"], ["the", "following"], ["same", "text"], ["exact", "text"],
    ]

    private static func closingQuote(for character: Character) -> Character? {
        switch character {
        case "\"": return "\""
        case "\u{201C}": return "\u{201D}"
        case "\u{2018}": return "\u{2019}"
        case "'": return "'"
        case "«": return "»"
        default: return nil
        }
    }

    /// Whether a quoted phrase immediately follows a writing cue and is not introduced as a topic.
    private static func hasQuotedDictation(_ text: String) -> Bool {
        let characters = Array(text)
        var index = 0
        while index < characters.count {
            if let close = closingQuote(for: characters[index]) {
                var end = index + 1
                while end < characters.count, characters[end] != close { end += 1 }
                if end < characters.count {
                    let content = String(characters[(index + 1)..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !content.isEmpty {
                        let prefix = tokens(String(characters[0..<index]))
                        if let last = prefix.last, !topicPrepositions.contains(last), colonWritingCues.contains(last) {
                            return true
                        }
                    }
                    index = end + 1
                    continue
                }
            }
            index += 1
        }
        return false
    }

    private static func hasWritingColon(_ text: String) -> Bool {
        for colon in [":", "："] {
            guard let position = text.firstIndex(of: Character(colon)) else { continue }
            let prefix = tokens(String(text[..<position]))
            if let last = prefix.last, colonWritingCues.contains(last) { return true }
        }
        return false
    }

    private static func isLiteral(_ raw: String, tokens: [String]) -> Bool {
        if hasWritingColon(raw) { return true }
        if hasQuotedDictation(raw) { return true }
        // Exact digits: "اكتب 1990", "اكتب رقم 1990".
        if tokens.count == 2, writeCueTokens.contains(tokens[0]), tokens[1].allSatisfy({ $0.isNumber }) { return true }
        if tokens.count == 3, writeCueTokens.contains(tokens[0]), ["رقم", "number", "no"].contains(tokens[1]),
           tokens[2].allSatisfy({ $0.isNumber }) { return true }
        if literalPhrases.contains(where: { contains(tokens, $0) }) { return true }
        if tokens.contains(where: { literalTokens.contains($0) }) { return true }
        return false
    }

    // MARK: - Authoring

    private static let arabicComposePrefixes: [String] = [
        "اكتبلي", "اكتبيلي", "اكتبلنا", "اكتبولي", "صغلي", "صيغلي", "الفلي",
        "لخصلي", "ترجملي", "حررلي", "جهزلي", "سويلي", "رتبلي",
    ]

    private static let arabicObjectVerbs: Set<String> = [
        "اكتب", "اكتبي", "اكتبوا", "صغ", "صيغ", "صوغ", "الف", "حرر", "جهز",
        "اعد", "انشي", "رتب", "حول", "سوي", "اعمل",
    ]

    private static let arabicContentNouns: Set<String> = [
        "حل", "حلا", "رد", "ردا", "جواب", "جوابا", "رساله", "منشور", "بوست", "تغريده",
        "تعليق", "تعليقا", "مقال", "مقاله", "شرح", "ملخص", "خطاب", "ايميل", "بريد",
        "كابشن", "قصه", "قصيده", "دعوه", "تهنئه", "تعزيه", "وصف", "سيره", "نبذه",
        "برودكاست", "صياغه", "مسج",
    ]

    private static let forMe: Set<String> = ["لي", "لنا", "الي", "النا"]

    private static let directEnglishVerbs: Set<String> = [
        "rewrite", "rephrase", "paraphrase", "summarize", "summarise", "translate",
    ]

    private static let englishObjectVerbs: Set<String> = ["write", "draft", "compose", "formulate", "craft"]

    private static let englishContentNouns: Set<String> = [
        "reply", "replies", "message", "messages", "post", "posts", "tweet", "tweets",
        "email", "emails", "mail", "letter", "essay", "paragraph", "caption", "comment",
        "comments", "response", "answer", "solution", "summary", "description", "bio",
        "story", "poem", "article", "note", "text", "script", "speech", "something", "anything",
    ]

    private static func isCompose(_ tokens: [String]) -> Bool {
        for (index, token) in tokens.enumerated() {
            let candidates = [token, dropConjunction(token)]
            for candidate in candidates where !candidate.isEmpty {
                if arabicComposePrefixes.contains(where: { candidate.hasPrefix($0) }) { return true }
                if candidate.hasPrefix("لخص") || candidate.hasPrefix("ترجم") { return true }
                if directEnglishVerbs.contains(candidate) { return true }
                if arabicObjectVerbs.contains(candidate) {
                    if index + 1 < tokens.count {
                        let next = tokens[index + 1]
                        if forMe.contains(next) { return true }
                        for offset in 1...3 where index + offset < tokens.count {
                            if arabicContentNouns.contains(withoutArticle(tokens[index + offset])) { return true }
                        }
                    }
                }
                if englishObjectVerbs.contains(candidate) {
                    if index + 1 < tokens.count, ["me", "us"].contains(tokens[index + 1]) { return true }
                    for offset in 1...5 where index + offset < tokens.count {
                        let next = tokens[index + offset]
                        if englishContentNouns.contains(next) { return true }
                    }
                }
                if candidate == "come", index + 2 < tokens.count, tokens[index + 1] == "up", tokens[index + 2] == "with" {
                    for offset in 3...6 where index + offset < tokens.count {
                        if englishContentNouns.contains(tokens[index + offset]) { return true }
                    }
                }
            }
        }
        return false
    }

    // MARK: - Sending

    private static func withoutPayload(_ text: String) -> String {
        let characters = Array(text)
        var result = ""
        var index = 0
        while index < characters.count {
            if let close = closingQuote(for: characters[index]) {
                var end = index + 1
                while end < characters.count, characters[end] != close { end += 1 }
                if end < characters.count {
                    index = end + 1
                    result.append(" ")
                    continue
                }
            }
            result.append(characters[index])
            index += 1
        }
        for colon in [":", "："] {
            if let position = result.firstIndex(of: Character(colon)) {
                let prefix = tokens(String(result[..<position]))
                if let last = prefix.last, colonWritingCues.contains(last) {
                    result = String(result[..<position])
                    break
                }
            }
        }
        return result
    }

    private static func mentionsSendRequest(_ tokens: [String]) -> Bool {
        for (index, token) in tokens.enumerated() {
            let bare = dropConjunction(token)
            if bare == "ارسال" || bare == "نشر" || bare == "تغريد" { continue }
            for stem in ["ارسل", "ابعث", "ابعت", "انشر", "غرد", "شارك"] where bare.hasPrefix(stem) {
                return true
            }
            let previous = index > 0 ? tokens[index - 1] : ""
            let next = index + 1 < tokens.count ? tokens[index + 1] : ""
            if next == "later" { continue }
            switch bare {
            case "send", "publish", "submit":
                return true
            case "share":
                if next != "sheet" { return true }
            case "post", "tweet":
                if ["it", "this", "that", "the", "and", "then", "now", "once"].contains(next)
                    || ["and", "then", "to", "please"].contains(previous) {
                    return true
                }
            default:
                break
            }
        }
        return false
    }

    private static let forbiddenPhrases: [[String]] = [
        ["لا", "ترسل"], ["ما", "ترسل"], ["لا", "ترسله"], ["ما", "ترسله"],
        ["لا", "ترسلي"], ["لا", "ترسلها"], ["ما", "ترسلها"], ["لا", "تنشر"],
        ["ما", "تنشر"], ["لا", "تنشره"], ["ما", "تنشره"], ["لا", "تنشرها"],
        ["بدون", "ارسال"], ["بدون", "نشر"], ["بدون", "ما", "ترسل"], ["بدون", "ما", "تنشر"],
        ["من", "دون", "ارسال"], ["من", "دون", "نشر"], ["بلا", "ارسال"], ["بلا", "نشر"],
        ["لا", "تبعث"], ["ما", "تبعث"], ["لا", "تبعت"], ["ما", "تبعت"],
        ["لا", "تبعثه"], ["ما", "تبعثه"], ["لا", "تبعتها"], ["ما", "تبعتها"],
        ["do", "not", "send"], ["dont", "send"], ["do", "not", "post"], ["dont", "post"],
        ["do", "not", "publish"], ["dont", "publish"], ["without", "sending"],
        ["without", "posting"], ["without", "publishing"], ["without", "sharing"],
        ["no", "sending"], ["no", "send"], ["no", "post"], ["no", "posting"],
        ["never", "send"], ["never", "post"], ["never", "publish"], ["do", "not", "share"],
        ["dont", "share"],
    ]

    private static func mentionsForbiddenSend(_ tokens: [String]) -> Bool {
        if forbiddenPhrases.contains(where: { contains(tokens, $0) }) { return true }
        for token in tokens {
            let bare = dropConjunction(token)
            for prefix in ["ماترسل", "لاترسل", "ماتنشر", "لاتنشر", "ماتبعث", "لاتبعث", "ماتابعت"] where bare.hasPrefix(prefix) {
                return true
            }
        }
        return false
    }
}
