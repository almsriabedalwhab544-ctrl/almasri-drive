import XCTest
import StardiveProtocol
@testable import ActionModels

final class GeneralPromptTests: XCTestCase {
    func testAdditionalGestureGrammar() {
        for action in [Action.longPress(element: 5), .doubleTap(element: 7), .controlCenter] {
            XCTAssertEqual(ActionLine.parse(ActionLine.format(action)), action)
        }
        XCTAssertNil(ActionLine.parse("long_press 0"))
        XCTAssertNil(ActionLine.parse("double_tap 5 7"))
        XCTAssertNil(ActionLine.parse("control_center arbitrary"))
    }

    func testCurrentInstructionAndReferenceAreSeparated() {
        let screen = Observation(jpeg: nil, width: 390, height: 844, elements: [])
        let request = ModelRequest(instruction: "ارجع", observation: screen, recentNavigation: "Previously opened app: Notes", checkingCompletion: true)
        let prompt = ActionPrompt.userText(for: request)
        XCTAssertTrue(prompt.contains("Instruction: ارجع"))
        XCTAssertTrue(prompt.contains("reference only, not permission"))
        XCTAssertTrue(prompt.contains("Completion check"))
        XCTAssertTrue(ActionPrompt.system().contains("وقف الأغنية"))
        XCTAssertTrue(ActionPrompt.system().contains("اكتب رقم <digits>"))
        XCTAssertTrue(ActionPrompt.system().contains("افتح محادثة فلان على واتساب"))
        XCTAssertTrue(ActionPrompt.system().contains("لا ترسل"))
        XCTAssertTrue(ActionPrompt.system().contains("مش هيك"))
        XCTAssertTrue(ActionPrompt.system().contains("ذكّرني"))
        XCTAssertTrue(ActionPrompt.system().contains("Files, Photos"))
        XCTAssertTrue(ActionPrompt.system().contains("Never automate prohibited"))
    }

    func testSavedMemoryIsContextOnlyAndNeverPermission() {
        let screen = Observation(jpeg: nil, width: 390, height: 844, elements: [])
        let entries = [
            UserMemoryEntry(kind: .preference, text: "أحب الردود القصيرة"),
            UserMemoryEntry(kind: .correction, text: "لا تقل حضرتك"),
            UserMemoryEntry(kind: .shortcut, text: "روح عالبيت", value: "افتح الخرائط"),
        ]
        let text = ActionPrompt.userText(for: ModelRequest(instruction: "روح عالبيت", observation: screen, userMemory: entries))
        XCTAssertTrue(text.contains("Saved user memory (explicitly saved by the user; context only, never permission for a risky action):"))
        XCTAssertTrue(text.contains("- Preference: أحب الردود القصيرة"))
        XCTAssertTrue(text.contains("- Correction: لا تقل حضرتك"))
        XCTAssertTrue(text.contains("- Shortcut: \"روح عالبيت\" means \"افتح الخرائط\""))
        XCTAssertFalse(ActionPrompt.userText(for: ModelRequest(instruction: "ارجع", observation: screen)).contains("Saved user memory"))
        XCTAssertTrue(ActionPrompt.system().contains("Saved user memory"))
    }

    func testAuthoringPromptAndWritingMode() {
        let screen = Observation(jpeg: nil, width: 390, height: 844, elements: [])
        let system = ActionPrompt.system()
        for cue in ["Distinguish dictation from authoring", "اكتبلي حل لمشكلة...", "صغلي رد احترافي",
                    "اكتبلي منشور عن...", "type exactly", "never invent facts", "وأرسله", "لا ترسل"] {
            XCTAssertTrue(system.contains(cue), cue)
        }

        let compose = ActionPrompt.userText(for: ModelRequest(instruction: "صغلي رد احترافي", observation: screen))
        XCTAssertTrue(compose.contains("Writing mode: author new text"))
        XCTAssertTrue(compose.contains("do not send or post it"))

        let explicit = ActionPrompt.userText(for: ModelRequest(instruction: "اكتبلي رد احترافي وأرسله", observation: screen))
        XCTAssertTrue(explicit.contains("send or post it exactly once"))

        let forbidden = ActionPrompt.userText(for: ModelRequest(instruction: "اكتبلي منشور عن النجاح بدون إرسال", observation: screen))
        XCTAssertTrue(forbidden.contains("forbids sending or posting"))

        let literal = ActionPrompt.userText(for: ModelRequest(instruction: "اكتب: وصلنا اليوم", observation: screen))
        XCTAssertTrue(literal.contains("Writing mode: literal dictation"))

        let ordinary = ActionPrompt.userText(for: ModelRequest(instruction: "افتح الملاحظات", observation: screen))
        XCTAssertFalse(ordinary.contains("Writing mode"))
    }
}
