import Foundation

/// Arabic text folding shared by deterministic matchers: lower-cased, without diacritics or
/// tatweel, with hamza, taa marbuta and alif maqsura variants folded to their plain forms.
enum ArabicText {
    static func fold(_ text: String) -> String {
        var result = ""
        for scalar in text.lowercased().unicodeScalars {
            let value = scalar.value
            if (0x064B...0x065F).contains(value) || value == 0x0670 || value == 0x0640 { continue }
            switch scalar {
            case "أ", "إ", "آ", "ٱ": result.append("ا")
            case "ة": result.append("ه")
            case "ى": result.append("ي")
            case "ؤ": result.append("و")
            case "ئ": result.append("ي")
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result
    }
}
