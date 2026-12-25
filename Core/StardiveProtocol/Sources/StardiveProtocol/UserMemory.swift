import Foundation

/// A user-approved item remembered between sessions. Nothing is extracted automatically from
/// conversations: entries exist only after an explicit "save ..." command while persistence is
/// enabled in Settings, and secrets are rejected by `UserMemoryPolicy`.
public enum UserMemoryKind: String, Codable, CaseIterable, Sendable {
    case preference
    case shortcut
    case correction
}

public struct UserMemoryEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var kind: UserMemoryKind
    /// For a shortcut this is the trigger phrase; otherwise the remembered rule or preference.
    public var text: String
    /// Shortcut target instruction; empty for preferences and corrections.
    public var value: String
    public let createdAt: Date

    public init(id: UUID = UUID(), kind: UserMemoryKind, text: String, value: String = "", createdAt: Date = Date()) {
        self.id = id
        self.kind = kind
        self.text = text
        self.value = value
        self.createdAt = createdAt
    }
}

public enum UserMemoryRejection: Error, Equatable, Sendable {
    case notEnabled
    case empty
    case tooLong
    case secret
    case missingShortcutTarget
    case limitReached

    /// Short Arabic explanation suitable for a status line.
    public var message: String {
        switch self {
        case .notEnabled:
            "فعّل حفظ التفضيلات من الإعدادات أولاً."
        case .empty:
            "ما في نص لحفظه. مثال: احفظ تفضيل: أحب الردود القصيرة."
        case .tooLong:
            "النص طويل كثير. اختر جملة قصيرة لحفظها."
        case .secret:
            "ما حفظت: يبدو أنها تحتوي على معلومة حساسة مثل مفتاح أو كلمة سر. التفضيلات المحفوظة لا تشمل الأسرار."
        case .missingShortcutTarget:
            "الاختصار لازم يكون بصيغة: احفظ اختصار: العبارة = الأمر المطلوب."
        case .limitReached:
            "الذاكرة ممتلئة. احذف بعض العناصر من الإعدادات قبل الحفظ."
        }
    }
}

/// Validation and sanitising for user memory. Rejects anything that looks like a credential,
/// payment number or verification code, and bounds the size of every entry.
public enum UserMemoryPolicy {
    public static let maxEntries = 50
    public static let maxTextLength = 280
    public static let maxValueLength = 400

    private static let secretMarkers = [
        "sk-", "sk_", "api key", "api_key", "apikey", "bearer ", "password", "passwd", "passcode",
        "private key", "secret key", "access token", "refresh token", "-----begin",
        "مفتاح api", "مفتاح سري", "مفتاحك", "كلمه السر", "كلمه المرور", "الرقم السري", "الرمز السري",
        "رمز التحقق", "رمز الدخول", "كود التحقق", "كود الدخول", "باسورد", "باس وورد", "pin code",
        "cvv", "رمز cvv", "رقم البطاقه", "رقم الحساب البنكي", "iban", "ايبان", "otp",
    ]

    /// Trims outer whitespace and collapses runs of spaces and newlines to one space.
    public static func cleaned(_ input: String) -> String {
        input.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    public static func validate(kind: UserMemoryKind, text: String, value: String) throws -> (text: String, value: String) {
        let text = cleaned(text)
        var value = kind == .shortcut ? cleaned(value) : ""
        guard !text.isEmpty else { throw UserMemoryRejection.empty }
        guard text.count <= maxTextLength, value.count <= maxValueLength else { throw UserMemoryRejection.tooLong }
        if kind == .shortcut {
            value = value.trimmingCharacters(in: CharacterSet(charactersIn: " \t:،,-—–"))
            guard !text.isEmpty, !value.isEmpty else { throw UserMemoryRejection.missingShortcutTarget }
            guard value.count <= maxValueLength else { throw UserMemoryRejection.tooLong }
        }
        let combined = text + " " + value
        guard !looksLikeSecret(combined) else { throw UserMemoryRejection.secret }
        return (text, value)
    }

    /// True when text contains marker words or shapes that commonly belong to credentials or
    /// payment data. Deliberately conservative: refusing a harmless note is better than storing
    /// a secret.
    public static func looksLikeSecret(_ input: String) -> Bool {
        let folded = fold(input)
        if secretMarkers.contains(where: { folded.contains($0) }) { return true }
        let lower = folded.lowercased()
        for pattern in [
            #"(?i)(?:^|[^a-z0-9])[a-z0-9_\-]{28,}(?:$|[^a-z0-9])"#,
            #"(?:^|[^0-9])[0-9](?:[ \-]?[0-9]){12,18}(?:$|[^0-9])"#,
            #"(?i)\b(?:token|secret)\s*[:=]\s*\S+"#,
        ] {
            if lower.range(of: pattern, options: .regularExpression) != nil { return true }
        }
        return false
    }

    /// Folding used for matching: lower-case, no diacritics/tatweel, hamza and taa-marbuta
    /// variants folded to their plain forms.
    public static func fold(_ text: String) -> String {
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

    /// Key used to compare shortcut triggers with spoken utterances: folded, punctuation
    /// stripped, single spaces.
    public static func shortcutKey(_ text: String) -> String {
        fold(text)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .joined(separator: " ")
    }
}

/// The result of looking at an utterance for an explicit user-memory command.
public enum UserMemoryParseResult: Equatable, Sendable {
    case none
    case save(kind: UserMemoryKind, text: String, value: String)
    case invalid(UserMemoryRejection)
}

/// Recognises only explicit commands, in Arabic or English:
/// - "احفظ تفضيل: ..." / "save preference: ..."
/// - "احفظ تصحيح: ..." / "save correction: ..."
/// - "احفظ اختصار: العبارة = الأمر" / "save shortcut: phrase = instruction"
/// Anything else is `.none` and goes down the normal path; text is never saved automatically.
public enum UserMemoryCommand {
    public static func parse(_ utterance: String) -> UserMemoryParseResult {
        let trimmed = utterance.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .none }
        let words = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.count >= 2 else { return .none }
        let verb = UserMemoryPolicy.shortcutKey(words[0])
        let keywordParts = words[1].split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let target = UserMemoryPolicy.shortcutKey(keywordParts[0])
        let isArabic = verb == "احفظ"
        let isEnglish = verb == "save"
        guard isArabic || isEnglish else { return .none }

        let kind: UserMemoryKind
        switch target {
        case "تفضيل", "تفضيلي", "تفضيلاتي", "preference", "preferences":
            kind = .preference
        case "تصحيح", "تصحيحك", "اخطاء", "correction", "corrections":
            kind = .correction
        case "اختصار", "اختصارات", "اختصاري", "shortcut", "shortcuts":
            kind = .shortcut
        default:
            return .none
        }

        // words.dropFirst(2) drops the separator token; text after an attached colon in the
        // keyword word is preserved as the start of the remembered text.
        var remainderWords = Array(words.dropFirst(2))
        if keywordParts.count == 2, !keywordParts[1].isEmpty {
            remainderWords.insert(keywordParts[1], at: 0)
        }
        var rest = remainderWords.joined(separator: " ")
        rest = rest.trimmingCharacters(in: CharacterSet(charactersIn: " \t:،,-—–"))
        if kind == .shortcut {
            guard let split = splitShortcut(rest) else {
                return .invalid(rest.isEmpty ? .empty : .missingShortcutTarget)
            }
            do {
                let (text, value) = try UserMemoryPolicy.validate(kind: kind, text: split.trigger, value: split.target)
                return .save(kind: kind, text: text, value: value)
            } catch let rejection as UserMemoryRejection {
                return .invalid(rejection)
            } catch {
                return .invalid(.empty)
            }
        }
        do {
            let (text, value) = try UserMemoryPolicy.validate(kind: kind, text: rest, value: "")
            return .save(kind: kind, text: text, value: value)
        } catch let rejection as UserMemoryRejection {
            return .invalid(rejection)
        } catch {
            return .invalid(.empty)
        }
    }

    /// Splits "trigger = target" on arrows, equals or Arabic "يعني"/"نفّذ". The first separator
    /// wins; trigger and target must both be non-empty (checked by validation).
    private static func splitShortcut(_ rest: String) -> (trigger: String, target: String)? {
        let separators = ["=>", "->", "←", "→", "=", " يعني ", " معناها ", " نفذ ", " نفّذ ", " يقول "]
        let folded = UserMemoryPolicy.fold(rest)
        // Find separators on the folded text, then slice the original by String.Index distance
        // where lengths differ (diacritics removed by folding make direct indexing unsafe), so
        // first try the original text and then the folded text for Arabic diacritic variants.
        for source in [rest, folded] {
            for separator in separators {
                if let range = source.range(of: separator, options: [.caseInsensitive]) {
                    let trigger = String(source[..<range.lowerBound]).trimmingCharacters(in: CharacterSet(charactersIn: " \t:،,"))
                    let target = String(source[range.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: " \t:،,."))
                    if !trigger.isEmpty, !target.isEmpty { return (trigger, target) }
                }
            }
        }
        return nil
    }
}

/// File-backed, thread-safe storage for consent-enabled user memory. Persistence is off by
/// default; entries are kept only while the user has enabled it, and deleting them removes them
/// from disk immediately. No API keys, runner pairing or conversation logs are stored here.
public final class UserMemoryStore: @unchecked Sendable {
    public struct Snapshot: Codable, Equatable, Sendable {
        public var enabled: Bool
        public var entries: [UserMemoryEntry]

        public init(enabled: Bool = false, entries: [UserMemoryEntry] = []) {
            self.enabled = enabled
            self.entries = entries
        }
    }

    private let lock = NSLock()
    private let fileURL: URL
    private var snapshot: Snapshot

    public init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        if let data = try? Data(contentsOf: self.fileURL),
           let loaded = try? JSONDecoder().decode(Snapshot.self, from: data) {
            snapshot = loaded
        } else {
            snapshot = Snapshot()
        }
    }

    public static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return base.appendingPathComponent("ALMASRI-DRIVE", isDirectory: true).appendingPathComponent("user-memory.json")
    }

    /// Explicit consent to persist and use memory between sessions. Turning it off immediately
    /// stops saving and stops using saved entries; it does not delete them.
    public var isEnabled: Bool {
        get { lock.withLock { snapshot.enabled } }
        set {
            lock.withLock {
                snapshot.enabled = newValue
                persistLocked()
            }
        }
    }

    public var entries: [UserMemoryEntry] {
        lock.withLock { snapshot.entries }
    }

    /// Entries to send to the model; empty while persistence/use is disabled.
    public func promptEntries() -> [UserMemoryEntry] {
        lock.withLock { snapshot.enabled ? snapshot.entries : [] }
    }

    @discardableResult
    public func add(kind: UserMemoryKind, text: String, value: String = "") throws -> UserMemoryEntry {
        let cleaned = try UserMemoryPolicy.validate(kind: kind, text: text, value: value)
        return try lock.withLock {
            guard snapshot.enabled else { throw UserMemoryRejection.notEnabled }
            if let existing = snapshot.entries.first(where: {
                $0.kind == kind && $0.text == cleaned.text && $0.value == cleaned.value
            }) {
                return existing
            }
            guard snapshot.entries.count < UserMemoryPolicy.maxEntries else {
                throw UserMemoryRejection.limitReached
            }
            let entry = UserMemoryEntry(kind: kind, text: cleaned.text, value: cleaned.value)
            snapshot.entries.append(entry)
            persistLocked()
            return entry
        }
    }

    public func remove(id: UUID) {
        lock.withLock {
            snapshot.entries.removeAll { $0.id == id }
            persistLocked()
        }
    }

    /// Deletes every saved entry. Consent stays as the user set it.
    public func removeAll() {
        lock.withLock {
            snapshot.entries.removeAll()
            persistLocked()
        }
    }

    /// The instruction a saved shortcut maps this utterance to, or nil. Disabled memory and
    /// non-matching utterances return nil. Matching ignores case, Arabic diacritics, hamza and
    /// taa-marbuta spelling, punctuation and extra spaces.
    public func resolveShortcut(_ utterance: String) -> String? {
        lock.withLock {
            guard snapshot.enabled else { return nil }
            let wanted = UserMemoryPolicy.shortcutKey(utterance)
            guard !wanted.isEmpty else { return nil }
            return snapshot.entries.first {
                $0.kind == .shortcut && UserMemoryPolicy.shortcutKey($0.text) == wanted
            }?.value
        }
    }

    private func persistLocked() {
        let directory = fileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // Storage failure must not crash a session; the in-memory state stays consistent and
            // the next change tries again.
        }
    }
}
