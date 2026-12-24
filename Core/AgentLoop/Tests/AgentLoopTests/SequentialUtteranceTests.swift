import XCTest
import StardiveProtocol
@testable import AgentLoop

final class SequentialUtteranceTests: XCTestCase {
    func testCommandsRunSeparatelyInOrder() async {
        let h = Harness { $0.sequentialUtterances = true; $0.correctionWindow = 0 }
        let gate = Gate()
        h.phone.holdPerforms(at: gate, honouringCancellation: true)
        h.model.reply(.open(app: "Notes"), .done(summary: "Opened"))
        h.model.reply(.say(text: "Second"), .done(summary: "Answered"))
        await h.say("open Notes")
        await eventually("first action started") { h.phone.started.count == 1 }
        await h.say("what is on screen")
        XCTAssertEqual(h.instructions, ["open Notes"])
        gate.open()
        await h.backToListening(2)
        XCTAssertEqual(h.instructions, ["open Notes", "what is on screen"])
        XCTAssertEqual(h.model.requests.values.last?.history, [])
        XCTAssertEqual(h.phone.performed.values, [.open(app: "Notes")])
    }

    func testStopClearsPendingCommands() async {
        let h = Harness { $0.sequentialUtterances = true }
        let gate = Gate()
        h.phone.holdPerforms(at: gate, honouringCancellation: true)
        h.model.reply(.open(app: "Notes"), .done(summary: "Opened"))
        await h.say("open Notes")
        await eventually("first action started") { h.phone.started.count == 1 }
        await h.say("second instruction")
        await h.say("وقف")
        gate.open()
        await h.backToListening()
        XCTAssertEqual(h.instructions, ["open Notes"])
    }
}
