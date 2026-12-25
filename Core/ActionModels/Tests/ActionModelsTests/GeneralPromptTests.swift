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
    }
}
