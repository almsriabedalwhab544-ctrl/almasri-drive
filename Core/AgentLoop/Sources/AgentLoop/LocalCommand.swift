import Foundation

/// An utterance the loop acts on itself, at once, without asking the model.
///
/// A command is recognised only when it is the whole utterance after normalising: case and
/// punctuation are ignored, Arabic diacritics and hamza/taa-marbuta variants are folded, filler
/// words ("please", "okay", "now", "just", "um", "uh") are dropped, an immediately repeated word
/// counts once and a leading wake phrase such as "يا مصري" or "يا المصري درايف" is skipped, so
/// "Stop!", "please stop", "stop stop stop", "وقف", "بس" and "يا مصري وقف" all stop. A longer
/// instruction that merely contains a command, such as "stop the timer" or "scroll down and tap
/// Save", goes to the model.
///
/// Both the spoken words and the phrases below are folded the same way, so dialect spellings
/// like "الرئيسية" and "الشاشه الرئيسيه" match the same phrase.
///
/// "Go back" is deliberately absent: iOS has no universal back, so the model handles it.
enum LocalCommand: Equatable {
    /// Halt the current task and any countdown.
    case stop
    /// Press Home.
    case home
    /// Reveal content further down the page.
    case scrollDown
    /// Reveal content further up the page.
    case scrollUp

    init?(utterance: String) {
        let words = Self.withoutWake(Self.normalised(utterance))
        guard !words.isEmpty else { return nil }
        if Self.stopPhrases.contains(words) {
            self = .stop
        } else if Self.homePhrases.contains(words) {
            self = .home
        } else if Self.scrollDownPhrases.contains(words) {
            self = .scrollDown
        } else if Self.scrollUpPhrases.contains(words) {
            self = .scrollUp
        } else {
            return nil
        }
    }

    private static let stopPhrases = phrases([
        "stop", "stop it", "cancel", "cancel it", "cancel that", "never mind", "nevermind",
        "وقف", "توقف", "توقفي", "وقفي", "إلغاء", "الإلغاء", "بس", "خلاص", "كفى", "كفي", "يكفي",
    ])

    private static let homePhrases = phrases([
        "home", "go home", "go to home", "home screen", "go to the home screen",
        "الشاشة الرئيسية", "افتح الشاشة الرئيسية", "الرئيسية",
        "روح عالرئيسية", "روح ع الرئيسية", "روح للرئيسية", "رجعني للرئيسية", "رجعني عالرئيسية",
    ])

    private static let scrollDownPhrases = phrases([
        "scroll down", "scroll down a bit",
        "انزل لتحت", "انزل تحت", "نزل تحت", "نزل لتحت", "مرر للأسفل", "مرر لتحت", "انزل",
    ])

    private static let scrollUpPhrases = phrases([
        "scroll up", "scroll up a bit",
        "اطلع لفوق", "اطلع فوق", "طلع فوق", "طلع لفوق", "مرر للأعلى", "مرر لفوق", "اطلع",
    ])

    private static func phrases(_ raw: [String]) -> Set<String> {
        Set(raw.map { withoutWake(normalised($0)) })
    }

    private static let filler: Set<String> = ["please", "ok", "okay", "now", "just", "um", "uh"]

    static func hasWakePhrase(_ utterance: String) -> Bool {
        withoutWake(normalised(utterance)) != normalised(utterance)
    }

    /// Normalized utterance with a leading wake phrase removed.
    static func withoutWakePhrase(_ utterance: String) -> String {
        withoutWake(normalised(utterance))
    }

    private static func withoutWake(_ words: String) -> String {
        var parts = words.split(separator: " ").map(String.init)
        // Longest wake phrases first, so "يا المصري درايف خلاص" leaves "خلاص", not "درايف خلاص".
        if parts.count >= 3, parts[0] == "يا", parts[1] == "المصري", parts[2] == "درايف" {
            parts.removeFirst(3)
        } else if parts.count >= 2, parts[0] == "يا",
                  ["مصري", "المصري", "مساعد", "مساعدي", "درايف", "ستارديف"].contains(parts[1]) {
            parts.removeFirst(2)
        } else if parts.count >= 2, parts[0] == "المصري", parts[1] == "درايف" {
            parts.removeFirst(2)
        } else if parts.count >= 2, parts[0] == "hey", ["stardive", "assistant"].contains(parts[1]) {
            parts.removeFirst(2)
        }
        return parts.joined(separator: " ")
    }

    /// Lower-case words joined by single spaces, without punctuation, filler or stutters.
    static func normalised(_ utterance: String) -> String {
        var words: [String] = []
        let spoken = ArabicText.fold(utterance)
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "\u{2019}", with: "")
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        for word in spoken.map(String.init) where !filler.contains(word) && word != words.last {
            words.append(word)
        }
        return words.joined(separator: " ")
    }
}
