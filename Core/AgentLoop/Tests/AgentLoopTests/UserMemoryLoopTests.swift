import XCTest
import StardiveProtocol
@testable import AgentLoop

final class UserMemoryLoopTests: XCTestCase {
    private var files: [URL] = []

    override func tearDown() {
        for url in files { try? FileManager.default.removeItem(at: url) }
        files = []
    }

    private func makeStore(enabled: Bool = true) -> UserMemoryStore {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("almasri-loop-memory-\(UUID().uuidString).json")
        files.append(url)
        let store = UserMemoryStore(fileURL: url)
        store.isEnabled = enabled
        return store
    }

    private func waitFor(_ h: Harness, label: String) async {
        await eventually("status \(label)") { h.statuses.values.contains { $0.label == label } }
    }

    func testSaveIsRefusedUntilExplicitConsentIsEnabled() async {
        let store = makeStore(enabled: false)
        let h = Harness(memory: store) { $0.sequentialUtterances = true }
        await h.say("احفظ تفضيل: أحب الردود القصيرة")
        await waitFor(h, label: "ما انحفظ")
        await h.backToListening()
        XCTAssertTrue(store.entries.isEmpty)
        XCTAssertTrue(h.model.requests.values.isEmpty)
        XCTAssertTrue(h.phone.performed.values.isEmpty)
        XCTAssertTrue(h.statuses.values.contains { $0.detail.contains("فعّل حفظ التفضيلات") })
    }

    func testSaveCommandsStoreLocallyWithoutCallingModelOrPhone() async {
        let store = makeStore()
        let h = Harness(memory: store) { $0.sequentialUtterances = true }
        await h.say("احفظ تفضيل: أحب الردود القصيرة")
        await waitFor(h, label: "تم الحفظ")
        await h.backToListening()
        XCTAssertEqual(store.entries.count, 1)
        XCTAssertEqual(store.entries[0].kind, .preference)
        XCTAssertTrue(h.model.requests.values.isEmpty)
        XCTAssertTrue(h.phone.performed.values.isEmpty)

        await h.say("احفظ اختصار: روح عالبيت = افتح الخرائط وابحث عن البيت")
        await h.backToListening(2)
        XCTAssertEqual(store.entries.count, 2)
        XCTAssertEqual(store.entries[1].kind, .shortcut)
        XCTAssertEqual(store.entries[1].value, "افتح الخرائط وابحث عن البيت")
        XCTAssertTrue(h.model.requests.values.isEmpty)
    }

    func testShortcutResolvesBeforeModelAndSavedMemoryTravelsWithRequest() async throws {
        let store = makeStore()
        _ = try store.add(kind: .preference, text: "أحب الردود القصيرة")
        _ = try store.add(kind: .shortcut, text: "روح عالبيت", value: "افتح الخرائط وابحث عن البيت")
        let h = Harness(memory: store) { $0.sequentialUtterances = true }
        h.model.reply(.say(text: "تمام"), .done(summary: "Answered"))
        await h.say("روح عالبيت")
        await h.backToListening()
        XCTAssertEqual(h.model.requests.count, 1)
        XCTAssertEqual(h.model.requests.values[0].instruction, "افتح الخرائط وابحث عن البيت")
        XCTAssertEqual(h.model.requests.values[0].userMemory.map(\.text), ["أحب الردود القصيرة", "روح عالبيت"])
    }

    func testDisabledMemoryIsNeitherAppliedNorSent() async throws {
        let store = makeStore()
        _ = try store.add(kind: .shortcut, text: "روح عالبيت", value: "افتح الخرائط")
        store.isEnabled = false
        let h = Harness(memory: store) { $0.sequentialUtterances = true }
        h.model.reply(.say(text: "تمام"), .done(summary: "Answered"))
        await h.say("روح عالبيت")
        await h.backToListening()
        XCTAssertEqual(h.model.requests.count, 1)
        XCTAssertEqual(h.model.requests.values[0].instruction, "روح عالبيت")
        XCTAssertTrue(h.model.requests.values[0].userMemory.isEmpty)
    }

    func testSecretLookingSaveIsRejectedAndNothingIsStored() async {
        let store = makeStore()
        let h = Harness(memory: store) { $0.sequentialUtterances = true }
        await h.say("احفظ تفضيل: كلمة السر هي 1234")
        await waitFor(h, label: "ما انحفظ")
        await h.backToListening()
        XCTAssertTrue(store.entries.isEmpty)
        XCTAssertTrue(h.model.requests.values.isEmpty)
        XCTAssertTrue(h.statuses.values.contains { $0.detail.contains("حساسة") })
    }

    func testShortcutCannotBypassProhibitedAutomationGuard() async throws {
        let store = makeStore()
        _ = try store.add(kind: .shortcut, text: "سجلني", value: "سجلني تلقائياً في المسابقة")
        let h = Harness(memory: store) { $0.sequentialUtterances = true }
        await h.say("سجلني")
        await waitFor(h, label: "Not allowed")
        await h.backToListening()
        XCTAssertTrue(h.model.requests.values.isEmpty)
        XCTAssertTrue(h.phone.performed.values.isEmpty)
        XCTAssertEqual(store.entries.count, 1)
    }

    func testPartialMemoryCommandOrShortcutDoesNotStartEarlyTurn() async throws {
        let store = makeStore()
        _ = try store.add(kind: .shortcut, text: "روح عالبيت", value: "افتح الخرائط")
        let h = Harness(memory: store) { $0.startsWhileSpeaking = true }
        await h.hear("روح عالبيت")
        await h.hear("احفظ تفضيل: أحب الهدوء")
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertTrue(h.model.requests.values.isEmpty)
        XCTAssertEqual(store.entries.count, 1)
    }
}
