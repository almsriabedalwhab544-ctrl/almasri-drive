import Foundation
import StardiveProtocol

/// Deterministic fast path for obvious, low-risk commands that do not need the model.
/// This keeps simple requests quick and reduces model calls without guessing complex intent.
enum FastSimpleCommand: Equatable {
    case openApp(String)

    init?(utterance: String) {
        let cleaned = LocalCommand.normalised(utterance)
        guard !cleaned.isEmpty else { return nil }
        let words = cleaned.split(separator: " ").map(String.init)
        guard words.count >= 2, words.count <= 5 else { return nil }

        let prefixes = ["open", "launch", "افتح", "شغل", "فتح", "شعل"]
        guard let first = words.first, prefixes.contains(first) else { return nil }

        let restWords = Array(words.dropFirst())
        let rest = restWords.joined(separator: " ")
        if rest.isEmpty { return nil }
        // Avoid swallowing complex instructions.
        let blocked = ["و", "ثم", "وبعدين", "بعدها", "after", "then", "and", "ابحث", "دور", "اكتب", "رسل", "ارسل", "رساله", "message"]
        guard !restWords.contains(where: { blocked.contains($0) }) else { return nil }

        let canonical = AppNames.canonical(rest)
        // Only accept known app mappings; never guess arbitrary targets.
        guard canonical != rest else { return nil }
        // Exclude non-app surfaces that some users may phrase as "open ...".
        let nonApps = ["keyboard", "the keyboard", "لوحه المفاتيح", "الكيبورد", "مركز التحكم", "control center"]
        guard !nonApps.contains(rest) else { return nil }
        self = .openApp(canonical)
        return
        return nil
    }
}
