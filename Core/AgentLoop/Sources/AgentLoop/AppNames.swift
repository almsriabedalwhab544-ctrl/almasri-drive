import Foundation
import StardiveProtocol

/// Common Jordanian-Arabic names for apps, mapped to the names the on-phone runner resolves.
///
/// Keys are folded with the same rules as spoken input, so hamza/taa-marbuta spellings of the
/// same app name always meet in the dictionary.
enum AppNames {
    private static let aliases: [String: String] = {
        let entries: [(String, String)] = [
            ("واتساب", "WhatsApp"), ("الواتساب", "WhatsApp"), ("واتس اب", "WhatsApp"), ("whatsapp", "WhatsApp"),
            ("تلجرام", "Telegram"), ("تليجرام", "Telegram"), ("تلغرام", "Telegram"), ("التلجرام", "Telegram"), ("telegram", "Telegram"),
            ("انستقرام", "Instagram"), ("انستغرام", "Instagram"), ("انستا", "Instagram"), ("الانستقرام", "Instagram"), ("instagram", "Instagram"),
            ("فيسبوك", "Facebook"), ("فيس بوك", "Facebook"), ("الفيس", "Facebook"), ("facebook", "Facebook"),
            ("تيك توك", "TikTok"), ("تيكتوك", "TikTok"), ("tiktok", "TikTok"),
            ("سناب شات", "Snapchat"), ("سناب", "Snapchat"), ("سنابشات", "Snapchat"), ("snapchat", "Snapchat"),
            ("يوتيوب", "YouTube"), ("اليوتيوب", "YouTube"), ("youtube", "YouTube"),
            ("الملاحظات", "Notes"), ("ملاحظات", "Notes"), ("notes", "Notes"),
            ("الاعدادات", "Settings"), ("اعدادات", "Settings"), ("الضبط", "Settings"), ("settings", "Settings"),
            ("الكاميرا", "Camera"), ("كاميرا", "Camera"), ("camera", "Camera"),
            ("الصور", "Photos"), ("صور", "Photos"), ("photos", "Photos"),
            ("الرسايل", "Messages"), ("الرسائل", "Messages"), ("رسائل", "Messages"), ("messages", "Messages"),
            ("الهاتف", "Phone"), ("phone", "Phone"),
            ("التقويم", "Calendar"), ("تقويم", "Calendar"), ("calendar", "Calendar"),
            ("التذكيرات", "Reminders"), ("تذكيرات", "Reminders"), ("reminders", "Reminders"),
            ("الخرايط", "Maps"), ("الخرائط", "Maps"), ("خرايط", "Maps"), ("خرائط", "Maps"), ("maps", "Maps"),
            ("سفاري", "Safari"), ("المتصفح", "Safari"), ("safari", "Safari"),
            ("كروم", "Chrome"), ("جوجل كروم", "Chrome"), ("chrome", "Chrome"),
            ("سبوتيفاي", "Spotify"), ("spotify", "Spotify"),
            ("البريد", "Mail"), ("الايميل", "Mail"), ("mail", "Mail"),
            ("المنبه", "Clock"), ("الساعه", "Clock"), ("clock", "Clock"),
            ("الحاسبه", "Calculator"), ("الاله الحاسبه", "Calculator"), ("calculator", "Calculator"),
            ("الترجمه", "Translate"), ("ترجمه", "Translate"),
            ("الملفات", "Files"), ("ملفات", "Files"), ("files", "Files"),
        ]
        var map: [String: String] = [:]
        for (key, value) in entries {
            let folded = ArabicText.fold(key)
            map[folded] = value
            map[folded.replacingOccurrences(of: " ", with: "")] = value
        }
        return map
    }()

    /// The canonical app name for an opened app, or the same action when nothing maps.
    static func canonical(_ action: Action) -> Action {
        guard case .open(let app) = action else { return action }
        return .open(app: canonical(app))
    }

    static func canonical(_ app: String) -> String {
        let trimmed = app.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return app }
        var folded = ArabicText.fold(trimmed)
        for prefix in ["تطبيق ", "برنامج ", "app "] where folded.hasPrefix(prefix) {
            folded = String(folded.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        }
        return aliases[folded] ?? aliases[folded.replacingOccurrences(of: " ", with: "")] ?? trimmed
    }
}
