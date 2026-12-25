import XCTest
@testable import StardiveProtocol

final class WritingIntentTests: XCTestCase {
    func testDistinguishesLiteralDictationFromAuthoring() {
        let literal = [
            "اكتب: وصلنا اليوم الساعة خمسة",
            "اكتب \"مرحبا يا صديقي\"",
            "اكتب النص التالي: اجتماع الغد cancelled",
            "اكتب رقم 1990",
            "اكتب ١٩٩٠",
            "Write exactly: hello world",
            "Type \"good morning\"",
            "اكتب الكلام حرفياً بدون تعديل",
        ]
        for instruction in literal {
            XCTAssertEqual(WritingIntent(instruction: instruction)?.mode, .literal, instruction)
        }
        let compose = [
            "اكتبلي حل لمشكلة انقطاع النت",
            "صغلي رد احترافي",
            "اكتبلي منشور عن النجاح",
            "اكتب حل لمشكلة التدفئة",
            "اكتب رد احترافي",
            "اكتبي رسالة اعتذار لصديقي",
            "اكتب لي رسالة عن التعاون",
            "ألفلي رسالة تهنئة",
            "لخصلي المحادثة",
            "ترجملي النص للإنجليزي",
            "Write a professional reply",
            "Draft me a message about the meeting",
            "Write a post about success",
            "Compose an email to the team",
            "Rewrite this sentence",
            "اكتبلي منشور عن \"النجاح\"",
            "اكتبلي منشور بعنوان \"النجاح\"",
        ]
        for instruction in compose {
            XCTAssertEqual(WritingIntent(instruction: instruction)?.mode, .compose, instruction)
        }
        for instruction in ["افتح واتساب", "send it", "اكتب", "create a new post", "ابعت الرسالة", "ارجع"] {
            XCTAssertNil(WritingIntent(instruction: instruction), instruction)
        }
    }

    func testSendPermissionMustBeExplicitAndCanBeRefused() {
        XCTAssertFalse(WritingIntent(instruction: "اكتبلي حل لمشكلة انقطاع النت")!.asksToSend)
        XCTAssertFalse(WritingIntent(instruction: "صغلي رد احترافي")!.permitsSending)
        XCTAssertTrue(WritingIntent(instruction: "اكتبلي رد احترافي وأرسله")!.permitsSending)
        XCTAssertTrue(WritingIntent(instruction: "اكتبلي منشور عن النجاح وانشره")!.permitsSending)
        XCTAssertTrue(WritingIntent(instruction: "Write a reply and send it")!.permitsSending)
        XCTAssertTrue(WritingIntent(instruction: "Draft a post and publish it")!.permitsSending)

        let forbidden = WritingIntent(instruction: "اكتبلي رد احترافي وأرسله بدون إرسال")
        XCTAssertEqual(forbidden?.mode, .compose)
        XCTAssertFalse(forbidden!.permitsSending)
        let englishForbidden = WritingIntent(instruction: "Write a reply, don't send it")
        XCTAssertEqual(englishForbidden?.mode, .compose)
        XCTAssertFalse(englishForbidden!.permitsSending)

        let literal = WritingIntent(instruction: "اكتب: أرسل لي التقرير")
        XCTAssertEqual(literal?.mode, .literal)
        XCTAssertFalse(literal!.asksToSend, "words inside dictated text are not a send request")
    }
}
