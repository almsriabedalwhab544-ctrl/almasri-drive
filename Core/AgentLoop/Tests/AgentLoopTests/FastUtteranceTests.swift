import XCTest
import StardiveProtocol
@testable import AgentLoop

final class FastUtteranceTests: XCTestCase {
    func testExactNumericTypingNeverSends() {
        let keyboard = Screens.screen(app: "com.example.notes", keyboardVisible: true, [])
        XCTAssertEqual(FastUtterance.actions(for: "اكتب 1990", observation: keyboard, history: []), [.type(text: "1990"), .done(summary: "Typed")])
        XCTAssertEqual(FastUtterance.actions(for: "اكتب ١٩٩٠", observation: keyboard, history: []), [.type(text: "1990"), .done(summary: "Typed")])
        XCTAssertNil(FastUtterance.actions(for: "اكتب 1990 وارسله", observation: keyboard, history: []))
        XCTAssertNil(FastUtterance.actions(for: "اكتب 1990", observation: keyboard, history: [.init(action: .type(text: "1990"))]))
        XCTAssertNil(FastUtterance.actions(for: "اكتب 1990", observation: Screens.home, history: []))
    }

    func testOnlyUniqueVisibleNonSecureField() {
        let field = Screens.column([("TextField", "Message", "message")])
        let screen = Screens.screen(app: "com.example.chat", field)
        XCTAssertEqual(FastUtterance.actions(for: "افتح الكيبورد", observation: screen, history: []), [.tap(element: 1)])
        let secure = Screens.screen(app: "com.example.login", keyboardVisible: true, Screens.column([("SecureTextField", "Password", "password")]))
        XCTAssertNil(FastUtterance.actions(for: "اكتب 1990", observation: secure, history: []))
        let ambiguous = Screens.screen(app: "com.example.chat", Screens.column([("TextField", "One", ""), ("TextField", "Two", "")]))
        XCTAssertNil(FastUtterance.actions(for: "افتح الكيبورد", observation: ambiguous, history: []))
    }
}
