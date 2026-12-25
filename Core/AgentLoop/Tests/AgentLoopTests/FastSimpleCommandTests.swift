import XCTest
import StardiveProtocol
@testable import AgentLoop

final class FastSimpleCommandTests: XCTestCase {
    func testRecognisesSimpleOpenAppCommands() {
        XCTAssertEqual(FastSimpleCommand(utterance: "افتح واتساب"), .openApp("WhatsApp"))
        XCTAssertEqual(FastSimpleCommand(utterance: "open WhatsApp"), .openApp("WhatsApp"))
        XCTAssertEqual(FastSimpleCommand(utterance: "شغل الإعدادات"), .openApp("Settings"))
        XCTAssertEqual(FastSimpleCommand(utterance: "افتح الخرايط"), .openApp("Maps"))
    }

    func testRejectsComplexOrUnknownOpenCommands() {
        XCTAssertNil(FastSimpleCommand(utterance: "افتح واتساب وابعت رسالة"))
        XCTAssertNil(FastSimpleCommand(utterance: "افتح واتساب ثم دور على أحمد"))
        XCTAssertNil(FastSimpleCommand(utterance: "افتح التطبيق"))
        XCTAssertNil(FastSimpleCommand(utterance: "افتح الكيبورد"))
        XCTAssertNil(FastSimpleCommand(utterance: "open something nobody mapped"))
    }

    func testLoopRunsSimpleOpenAppWithoutModel() async {
        let h = Harness { $0.sequentialUtterances = true; $0.fastSimpleCommands = true }
        await h.say("افتح واتساب")
        await eventually("open WhatsApp performed") {
            h.phone.performed.values.contains(where: { if case .open(let app) = $0 { return app == "WhatsApp" } else { return false } })
        }
        await h.backToListening()
        XCTAssertTrue(h.model.requests.values.isEmpty)
    }

    func testShortcutCanOverrideFastSimpleCommand() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("almasri-fast-shortcut-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = UserMemoryStore(fileURL: url)
        store.isEnabled = true
        _ = try store.add(kind: .shortcut, text: "افتح واتساب", value: "افتح الإعدادات")
        let h = Harness(memory: store) { $0.sequentialUtterances = true; $0.fastSimpleCommands = true }
        await h.say("افتح واتساب")
        await eventually("shortcut target performed") {
            h.phone.performed.values.contains(where: { if case .open(let app) = $0 { return app == "Settings" } else { return false } })
        }
        await h.backToListening()
        XCTAssertFalse(h.phone.performed.values.contains(where: { if case .open(let app) = $0 { return app == "WhatsApp" } else { return false } }))
        XCTAssertTrue(h.model.requests.values.isEmpty)
    }
}
