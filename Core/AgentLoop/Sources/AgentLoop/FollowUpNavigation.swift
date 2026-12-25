import Foundation

enum FollowUpNavigation {
    static func isFollowUp(_ utterance: String) -> Bool {
        let words = LocalCommand.normalised(utterance).split(separator: " ").map(String.init)
        guard let first = words.first else { return false }
        let references: Set<String> = ["وبعدين", "بعدين", "ارجع", "رجع", "كمل", "كمّل", "تابع", "سكره", "سكّر", "وقفه", "افتحه", "هناك", "هون", "هسا", "هسه", "نزل", "نزّل", "انزل", "طلع", "اطلع", "then", "back", "continue", "next", "again", "there", "it"]
        return references.contains(first) || words.contains(where: { ["هاد", "هذا", "هاي", "نفسه", "إياه", "اياه", "إياها", "اياها", "it", "that", "there"].contains($0) })
    }

    static func safeAppName(_ name: String) -> String? {
        guard (1...40).contains(name.count),
              name.unicodeScalars.allSatisfy({ CharacterSet.letters.contains($0) || CharacterSet.whitespaces.contains($0) || $0 == "-" }),
              !name.contains(where: { $0.isNumber })
        else { return nil }
        return "Previously opened app: " + name
    }
}
