import XCTest
@testable import StardiveProtocol

final class UserMemoryTests: XCTestCase {
    private var url: URL!

    override func setUp() {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("almasri-memory-\(UUID().uuidString).json")
        try? FileManager.default.removeItem(at: url)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: url)
    }

    func testConsentIsOffByDefaultAndGatesEverything() throws {
        let store = UserMemoryStore(fileURL: url)
        XCTAssertFalse(store.isEnabled)
        XCTAssertTrue(store.promptEntries().isEmpty)
        XCTAssertNil(store.resolveShortcut("روح عالبيت"))
        XCTAssertThrowsError(try store.add(kind: .preference, text: "أحب الردود القصيرة")) { error in
            XCTAssertEqual(error as? UserMemoryRejection, .notEnabled)
        }

        store.isEnabled = true
        let reopened = UserMemoryStore(fileURL: url)
        XCTAssertTrue(reopened.isEnabled, "explicit consent survives relaunch")
        XCTAssertTrue(reopened.entries.isEmpty)
    }

    func testExplicitEntriesPersistAcrossReloadAndCanBeDeleted() throws {
        let store = UserMemoryStore(fileURL: url)
        store.isEnabled = true
        let preference = try store.add(kind: .preference, text: "أحب الردود القصيرة")
        let correction = try store.add(kind: .correction, text: "لا تقل حضرتك، قل كيفك")
        let shortcut = try store.add(kind: .shortcut, text: "روح عالبيت", value: "افتح الخرائط وابحث عن البيت")

        let reopened = UserMemoryStore(fileURL: url)
        XCTAssertEqual(reopened.entries.map(\.id), [preference.id, correction.id, shortcut.id])
        XCTAssertEqual(reopened.promptEntries().count, 3)
        XCTAssertEqual(reopened.resolveShortcut("روح عالبيت"), "افتح الخرائط وابحث عن البيت")
        XCTAssertEqual(reopened.resolveShortcut("  روح عالبيت! "), "افتح الخرائط وابحث عن البيت")
        XCTAssertNil(reopened.resolveShortcut("روح عالبيت واشتري خبز"))

        reopened.remove(id: correction.id)
        XCTAssertEqual(UserMemoryStore(fileURL: url).entries.count, 2)
        reopened.removeAll()
        XCTAssertTrue(UserMemoryStore(fileURL: url).entries.isEmpty)
        XCTAssertTrue(reopened.isEnabled, "deleting items does not revoke consent")
    }

    func testDuplicateEntriesAreNotStoredTwice() throws {
        let store = UserMemoryStore(fileURL: url)
        store.isEnabled = true
        let first = try store.add(kind: .preference, text: "أحب  القهوة   بلا سكر")
        let second = try store.add(kind: .preference, text: "أحب القهوة بلا سكر")
        XCTAssertEqual(first.id, second.id)
        XCTAssertEqual(store.entries.count, 1)
        XCTAssertEqual(first.text, "أحب القهوة بلا سكر")
    }

    func testDisablingConsentStopsUseWithoutDeleting() throws {
        let store = UserMemoryStore(fileURL: url)
        store.isEnabled = true
        _ = try store.add(kind: .shortcut, text: "افتح الملاحظات", value: "افتح الملاحظات")
        store.isEnabled = false
        XCTAssertEqual(store.entries.count, 1)
        XCTAssertTrue(store.promptEntries().isEmpty)
        XCTAssertNil(store.resolveShortcut("افتح الملاحظات"))
        XCTAssertThrowsError(try store.add(kind: .preference, text: "شيء")) { error in
            XCTAssertEqual(error as? UserMemoryRejection, .notEnabled)
        }
        store.isEnabled = true
        XCTAssertEqual(store.resolveShortcut("افتح الملاحظات"), "افتح الملاحظات")
    }

    func testCapacityLimit() throws {
        let store = UserMemoryStore(fileURL: url)
        store.isEnabled = true
        for index in 0..<UserMemoryPolicy.maxEntries {
            _ = try store.add(kind: .preference, text: "تفضيل رقم \(index)")
        }
        XCTAssertThrowsError(try store.add(kind: .preference, text: "تفضيل زائد")) { error in
            XCTAssertEqual(error as? UserMemoryRejection, .limitReached)
        }
    }

    func testShortcutTriggerFoldsSpellingAndPunctuation() throws {
        let store = UserMemoryStore(fileURL: url)
        store.isEnabled = true
        _ = try store.add(kind: .shortcut, text: "روح على الرئيسية", value: "روح عالرئيسية")
        XCTAssertEqual(store.resolveShortcut("روح علي الرئيسيه؟"), "روح عالرئيسية")
    }

    func testParserRecognisesOnlyExplicitSaveCommands() {
        XCTAssertEqual(UserMemoryCommand.parse("احفظ تفضيل: أحب القهوة بلا سكر"),
                       .save(kind: .preference, text: "أحب القهوة بلا سكر", value: ""))
        XCTAssertEqual(UserMemoryCommand.parse("احفظ تفضيل:أحب الردود القصيرة"),
                       .save(kind: .preference, text: "أحب الردود القصيرة", value: ""))
        XCTAssertEqual(UserMemoryCommand.parse("احفظ تصحيح: لا تقل حضرتك"),
                       .save(kind: .correction, text: "لا تقل حضرتك", value: ""))
        XCTAssertEqual(UserMemoryCommand.parse("احفظ اختصار: روح عالبيت = افتح الخرائط وابحث عن البيت"),
                       .save(kind: .shortcut, text: "روح عالبيت", value: "افتح الخرائط وابحث عن البيت"))
        XCTAssertEqual(UserMemoryCommand.parse("احفظ اختصار روح عالبيت يعني افتح الخرائط"),
                       .save(kind: .shortcut, text: "روح عالبيت", value: "افتح الخرائط"))
        XCTAssertEqual(UserMemoryCommand.parse("save preference: reply in Jordanian Arabic"),
                       .save(kind: .preference, text: "reply in Jordanian Arabic", value: ""))
        XCTAssertEqual(UserMemoryCommand.parse("save shortcut: home = open Maps"),
                       .save(kind: .shortcut, text: "home", value: "open Maps"))

        XCTAssertEqual(UserMemoryCommand.parse("احفظ هذه الصورة"), .none)
        XCTAssertEqual(UserMemoryCommand.parse("save this photo"), .none)
        XCTAssertEqual(UserMemoryCommand.parse("افتح الملاحظات"), .none)
        XCTAssertEqual(UserMemoryCommand.parse(""), .none)
    }

    func testParserExplainsMissingOrUnsafeContent() {
        XCTAssertEqual(UserMemoryCommand.parse("احفظ تفضيل"), .invalid(.empty))
        XCTAssertEqual(UserMemoryCommand.parse("احفظ اختصار: روح عالبيت"), .invalid(.missingShortcutTarget))
        XCTAssertEqual(UserMemoryCommand.parse("احفظ اختصار: = افتح الخرائط"), .invalid(.missingShortcutTarget))
        XCTAssertEqual(UserMemoryCommand.parse("احفظ تفضيل: مفتاحي sk-abc123456"), .invalid(.secret))
        XCTAssertEqual(UserMemoryCommand.parse("احفظ تصحيح: كلمة السر هي 1234"), .invalid(.secret))
        XCTAssertEqual(UserMemoryCommand.parse("احفظ تفضيل: بطاقتي 4111 1111 1111 1111"), .invalid(.secret))
        XCTAssertEqual(UserMemoryCommand.parse("احفظ تفضيل: a1b2c3d4e5f6g7h8i9j0k1l2m3n4o5p6"), .invalid(.secret))
        XCTAssertEqual(UserMemoryCommand.parse("احفظ اختصار: " + String(repeating: "طول ", count: 150)),
                       .invalid(.missingShortcutTarget))
        XCTAssertEqual(UserMemoryCommand.parse("احفظ تفضيل: " + String(repeating: "طول ", count: 150)),
                       .invalid(.tooLong))
    }
}
