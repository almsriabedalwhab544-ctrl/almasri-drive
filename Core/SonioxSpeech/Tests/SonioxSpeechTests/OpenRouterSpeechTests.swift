import Foundation
import StardiveProtocol
import XCTest
@testable import SonioxSpeech

final class OpenRouterSpeechTests: XCTestCase {
    private let silence = Data(repeating: 0, count: 16_000)
    private let speech = audio(6_400)
    private let cloudflareSilence = Data(repeating: 0, count: 22_400)

    func testNoisyCaptionPhrasesAndUncertainFirstWordAreNotCommands() throws {
        let provider = CloudflareTranscription(deepgramLanguage: "ar-JO")
        XCTAssertFalse(provider.accepts("اشتركوا في القناة"))
        XCTAssertFalse(provider.accepts("ترجمة نانسي قنقر"))
        XCTAssertTrue(provider.accepts("اكتب اشتركوا في القناة"))
        let weak = #"{"results":{"channels":[{"alternatives":[{"transcript":"افتح الملاحظات","confidence":0.95,"words":[{"confidence":0.4},{"confidence":0.99}]}]}]}}"#
        XCTAssertNil(try CloudflareTranscription.novaText(from: Data(weak.utf8)))
    }

    func testLongNoiseIsDiscardedAndAudioCanResume() throws {
        var audio = CommandAudio(cloudflare: true)
        let frame = Data(repeating: 0x12, count: 640)
        var noise = Data()
        for _ in 0..<1510 { noise.append(frame) }
        XCTAssertTrue(try audio.append(noise).isEmpty)
        XCTAssertTrue(audio.takeRejectedLongClip())
        XCTAssertFalse(audio.takeRejectedLongClip())
        XCTAssertTrue(try audio.append(Data(repeating: 0, count: 640 * 40)).isEmpty)
        var speech = Data()
        for _ in 0..<12 { speech.append(frame) }
        speech.append(Data(repeating: 0, count: 640 * 40))
        XCTAssertEqual(try audio.append(speech).count, 1)
    }

    func testCloudflareWhisperUsesSameAccountOnlyAndEmitsCommands() async throws {
        let session = TranscriptionStub.session(cloudflare: true)
        let provider = try XCTUnwrap(CloudflareTranscription(accountID: String(repeating: "a", count: 32), language: "ar"))
        let recognizer = OpenRouterSpeechRecognizer(apiKey: "fake", model: .whisperTurbo, session: session,
                                                    makeSocket: { _ in fatalError("Not a live socket") }, cloudflare: provider)
        let recorder = EventRecorder(recognizer.events)
        try await recognizer.start(sampleRate: 16_000)
        recognizer.append(pcm16: speech + cloudflareSilence + speech + cloudflareSilence + speech + cloudflareSilence)
        try await eventually { recorder.finished }
        XCTAssertEqual(recorder.utterances, ["افتح الكيبورد"])
        XCTAssertEqual(recorder.failures.count, 1)
        XCTAssertTrue(recorder.failures[0].contains("429"))
        let request = try XCTUnwrap(TranscriptionStub.requests.first)
        XCTAssertEqual(request.url?.host, "api.cloudflare.com")
        XCTAssertTrue(request.url?.path.hasSuffix("/ai/run/@cf/openai/whisper-large-v3-turbo") == true)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer fake")
        let stream = try XCTUnwrap(request.httpBodyStream ?? request.httpBody.map(InputStream.init(data:)))
        stream.open()
        defer { stream.close() }
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: stream) as? [String: Any])
        XCTAssertEqual(body["language"] as? String, "ar")
        XCTAssertEqual(body["task"] as? String, "transcribe")
        XCTAssertEqual(body["beam_size"] as? Int, 5)
        XCTAssertEqual(body["condition_on_previous_text"] as? Bool, false)
        XCTAssertNil(body["initial_prompt"])
        XCTAssertEqual(body["vad_filter"] as? Bool, true)
        XCTAssertEqual(body["no_speech_threshold"] as? Double, 0.4)
        let decoded = try XCTUnwrap(Data(base64Encoded: XCTUnwrap(body["audio"] as? String)))
        XCTAssertEqual(decoded.dropFirst(44), speech + cloudflareSilence)
        XCTAssertNil(CloudflareTranscription(accountID: "https://other.example", language: "ar"))
        XCTAssertThrowsError(try CloudflareTranscription.text(from: Data(#"{"success":false,"result":{"text":"unexpected"}}"#.utf8)))
    }

    func testNovaBinaryRequestUsesJordanianLanguageAndSameCloudflareEndpoint() throws {
        let provider = try XCTUnwrap(CloudflareTranscription(accountID: String(repeating: "a", count: 32), language: "ar-JO", nova: true))
        let request = try provider.request(wav: speech, apiKey: "test")
        XCTAssertEqual(request.url?.host, "api.cloudflare.com")
        XCTAssertTrue(request.url?.path.hasSuffix("/ai/run/@cf/deepgram/nova-3") == true)
        let parameters = try XCTUnwrap(URLComponents(url: try XCTUnwrap(request.url), resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(parameters.first { $0.name == "language" }?.value, "ar-JO")
        XCTAssertEqual(parameters.count, 1)
        let retry = try provider.request(wav: speech, apiKey: "test", autoDetect: true)
        let retryParameters = try XCTUnwrap(URLComponents(url: try XCTUnwrap(retry.url), resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(retryParameters, [URLQueryItem(name: "detect_language", value: "true")])
        XCTAssertEqual(retry.httpBody, speech)
        XCTAssertTrue(CloudflareTranscription.containsArabicLetters("افتح Google"))
        XCTAssertFalse(CloudflareTranscription.containsArabicLetters("open Google"))
        XCTAssertEqual(request.httpBody, speech)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "audio/wav")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test")
        XCTAssertTrue(provider.accepts("افتح Google واكتب 1990"))
        XCTAssertFalse(provider.accepts("αυτά αγουν"))
        XCTAssertEqual(CloudflareTranscription(accountID: String(repeating: "a", count: 32), language: "ar-EG", nova: true)?.language, "ar-EG")
        XCTAssertEqual(CloudflareTranscription(accountID: String(repeating: "a", count: 32), language: "ar-JO")?.language, "ar")
    }

    func testCloudflareErrorDetailSanitizesCredentials() {
        let body = Data(#"{"success":false,"errors":[{"code":7003,"message":"Unsupported language ar. Bearer secret-key 12345678901234567890123456789012"}]}"#.utf8)
        let detail = CloudflareTranscription.errorDetail(from: body, secrets: ["secret-key", "12345678901234567890123456789012"])
        XCTAssertTrue(detail?.contains("7003") == true)
        XCTAssertTrue(detail?.contains("Unsupported language") == true)
        XCTAssertFalse(detail?.contains("secret-key") == true)
        XCTAssertFalse(detail?.contains("12345678901234567890123456789012") == true)
        XCTAssertNil(CloudflareTranscription.errorDetail(from: Data("non-JSON".utf8), secrets: []))
    }

    func testNovaArabic400RetriesOnceWithDetectionAndRejectsEnglish() async throws {
        let session = TranscriptionStub.session(cloudflare: true, nova: true, nova400: true)
        let provider = try XCTUnwrap(CloudflareTranscription(accountID: String(repeating: "a", count: 32), language: "ar-JO", nova: true))
        let recognizer = OpenRouterSpeechRecognizer(apiKey: "fake", model: .whisperTurbo, session: session,
                                                    makeSocket: { _ in fatalError("Not a live socket") }, cloudflare: provider)
        let recorder = EventRecorder(recognizer.events)
        try await recognizer.start(sampleRate: 16_000)
        recognizer.append(pcm16: speech + cloudflareSilence)
        try await eventually { recorder.finished }
        XCTAssertTrue(recorder.utterances.isEmpty)
        XCTAssertTrue(recorder.failures.first?.contains("Unsupported language") == true)
        let requests = TranscriptionStub.requests
        XCTAssertEqual(requests.count, 2)
        XCTAssertTrue(requests[0].url?.query?.contains("language=ar-JO") == true)
        XCTAssertTrue(requests[1].url?.query?.contains("detect_language=true") == true)
    }

    func testDirectDeepgramRequestKeepsAudioAndKeyOnDirectEndpoint() throws {
        let provider = CloudflareTranscription(deepgramLanguage: "ar-JO")
        let request = try provider.request(wav: speech, apiKey: "deepgram-test")
        XCTAssertEqual(request.url?.host, "api.deepgram.com")
        XCTAssertEqual(request.url?.path, "/v1/listen")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Token deepgram-test")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "audio/wav")
        XCTAssertEqual(request.httpBody, speech)
        let items = try XCTUnwrap(URLComponents(url: try XCTUnwrap(request.url), resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(items, [URLQueryItem(name: "model", value: "nova-3"), URLQueryItem(name: "language", value: "ar-JO")])
    }

    func testDirectDeepgramDoesNotRetryArabic400() async throws {
        let provider = CloudflareTranscription(deepgramLanguage: "ar-JO")
        let session = TranscriptionStub.session(nova: true, nova400: true)
        let recognizer = OpenRouterSpeechRecognizer(apiKey: "fake", model: .nova, session: session,
                                                    makeSocket: { _ in fatalError("Not a live socket") }, cloudflare: provider)
        let recorder = EventRecorder(recognizer.events)
        try await recognizer.start(sampleRate: 16_000)
        recognizer.append(pcm16: speech + cloudflareSilence)
        try await eventually { recorder.finished }
        XCTAssertTrue(recorder.utterances.isEmpty)
        XCTAssertEqual(TranscriptionStub.requests.count, 1)
        XCTAssertTrue(recorder.failures.first?.contains("Deepgram") == true)
        XCTAssertTrue(recorder.failures.first?.contains("Unsupported language") == true)
    }

    func testDirectDeepgramClearArabicUsesOnlyDirectProvider() async throws {
        let provider = CloudflareTranscription(deepgramLanguage: "ar-JO")
        let session = TranscriptionStub.session(nova: true)
        let recognizer = OpenRouterSpeechRecognizer(apiKey: "fake", model: .nova, session: session,
                                                    makeSocket: { _ in fatalError("Not a live socket") }, cloudflare: provider)
        let recorder = EventRecorder(recognizer.events)
        try await recognizer.start(sampleRate: 16_000)
        recognizer.append(pcm16: speech + cloudflareSilence + speech + cloudflareSilence + speech + cloudflareSilence)
        try await eventually { recorder.finished }
        XCTAssertTrue(recorder.events.contains(.unclear))
        XCTAssertEqual(recorder.utterances, ["افتح جوجل"])
        XCTAssertEqual(TranscriptionStub.requests.count, 3)
        XCTAssertTrue(TranscriptionStub.requests.allSatisfy {
            $0.url?.host == "api.deepgram.com" && $0.value(forHTTPHeaderField: "Authorization") == "Token fake"
        })
    }

    func testNovaConfidenceAndResponseEnvelope() throws {
        let direct = #"{"results":{"channels":[{"alternatives":[{"transcript":"افتح جوجل","confidence":0.97}]}]}}"#
        let wrapped = #"{"success":true,"result":\#(direct)}"#
        XCTAssertEqual(try CloudflareTranscription.novaText(from: Data(direct.utf8)), "افتح جوجل")
        XCTAssertEqual(try CloudflareTranscription.novaText(from: Data(wrapped.utf8)), "افتح جوجل")
        XCTAssertNil(try CloudflareTranscription.novaText(from: Data(#"{"results":{"channels":[{"alternatives":[{"transcript":"كلام غير واضح","confidence":0.25}]}]}}"#.utf8)))
        XCTAssertNil(try CloudflareTranscription.novaText(from: Data(#"{"results":{"channels":[{"alternatives":[{"transcript":"غير واضح"}]}]}}"#.utf8)))
        XCTAssertEqual(try CloudflareTranscription.novaText(from: Data(#"{"results":{"channels":[{"alternatives":[{"transcript":"","confidence":0}]}]}}"#.utf8)), "")
        XCTAssertThrowsError(try CloudflareTranscription.novaText(from: Data(#"{"success":false,"result":null}"#.utf8)))
    }

    func testNovaTransportDoesNotExecuteLowConfidenceThenAcceptsClearSpeech() async throws {
        let session = TranscriptionStub.session(cloudflare: true, nova: true)
        let provider = try XCTUnwrap(CloudflareTranscription(accountID: String(repeating: "a", count: 32), language: "ar-JO", nova: true))
        let recognizer = OpenRouterSpeechRecognizer(apiKey: "fake", model: .whisperTurbo, session: session,
                                                    makeSocket: { _ in fatalError("Not a live socket") }, cloudflare: provider)
        let recorder = EventRecorder(recognizer.events)
        try await recognizer.start(sampleRate: 16_000)
        recognizer.append(pcm16: speech + cloudflareSilence + speech + cloudflareSilence + speech + cloudflareSilence)
        try await eventually { recorder.finished }
        XCTAssertTrue(recorder.events.contains(.unclear))
        XCTAssertEqual(recorder.utterances, ["افتح جوجل"])
        XCTAssertEqual(recorder.failures.count, 1)
        XCTAssertTrue(TranscriptionStub.requests.allSatisfy { $0.url?.host == "api.cloudflare.com" && $0.url?.path.hasSuffix("/ai/run/@cf/deepgram/nova-3") == true })
    }

    func testArabicAcceptsMixedNamesAndRejectsMismatchedScript() throws {
        let provider = try XCTUnwrap(CloudflareTranscription(accountID: String(repeating: "a", count: 32), language: "ar"))
        XCTAssertTrue(provider.accepts("افتح تطبيق Google واكتب 1990"))
        XCTAssertTrue(provider.accepts("افتح أغنية إليسا بتكون"))
        XCTAssertTrue(provider.accepts("Google"))
        XCTAssertFalse(provider.accepts("αυτά αγουν οι τελείς από το μόνο"))
        XCTAssertFalse(provider.accepts("افتح привет"))
        let english = try XCTUnwrap(CloudflareTranscription(accountID: String(repeating: "a", count: 32), language: "en"))
        let request = try english.request(wav: Data(), apiKey: "fake")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any])
        XCTAssertEqual(body["language"] as? String, "en")
        XCTAssertNil(body["initial_prompt"])
    }

    func testCloudflareKeepsNaturalPauseAndSoftTailInOneClip() throws {
        var recorder = CommandAudio(cloudflare: true)
        let lead = Data(repeating: 0, count: 12_800)
        let pause = Data(repeating: 0, count: 17_920) // 560 ms
        let soft = Data((0..<3200).flatMap { _ in [UInt8(125), UInt8(0)] })
        XCTAssertTrue(try recorder.append(lead + speech + pause).isEmpty)
        XCTAssertTrue(try recorder.append(speech + soft + silence).isEmpty)
        let remainder = Data(repeating: 0, count: 6400)
        let clips = try recorder.append(remainder)
        XCTAssertEqual(clips.count, 1)
        XCTAssertEqual(clips.first?.dropFirst(44), lead + speech + pause + speech + soft + silence + remainder)
    }

    func testCloudflareQuietOnlyAndClickRemainNonCommands() throws {
        var recorder = CommandAudio(cloudflare: true)
        XCTAssertTrue(try recorder.append(cloudflareSilence + speech.prefix(640) + cloudflareSilence).isEmpty)
        XCTAssertTrue(try recorder.append(cloudflareSilence).isEmpty)
    }

    func testClipBoundariesAndWAVAcrossOddSizedBuffers() throws {
        var recorder = CommandAudio()
        let input = silence + speech + silence + speech + silence
        var clips: [Data] = []
        for start in stride(from: 0, to: input.count, by: 777) {
            clips += try recorder.append(input[start..<min(start + 777, input.count)])
        }
        XCTAssertEqual(clips.count, 2)
        let clip = try XCTUnwrap(clips.first)
        XCTAssertEqual(String(decoding: clip.prefix(4), as: UTF8.self), "RIFF")
        XCTAssertEqual(String(decoding: clip[8..<16], as: UTF8.self), "WAVEfmt ")
        XCTAssertEqual(Array(clip[20..<28]), [1, 0, 1, 0, 128, 62, 0, 0])
        XCTAssertEqual(Array(clip[34..<36]), [16, 0])
        XCTAssertEqual(String(decoding: clip[36..<40], as: UTF8.self), "data")
        XCTAssertEqual(clip.dropFirst(44), silence.prefix(6400) + speech + silence)
        XCTAssertEqual(clips.last?.dropFirst(44), speech + silence)
    }

    func testSilenceClicksAndUnboundedNoiseDoNotProduceCommands() throws {
        var recorder = CommandAudio()
        XCTAssertTrue(try recorder.append(silence + speech.prefix(640) + silence).isEmpty)
        // v16 rejects an overlong recording without tearing down the listening session.
        XCTAssertTrue(try recorder.append(Data(repeating: 42, count: 32_000 * 31)).isEmpty)
        XCTAssertTrue(recorder.takeRejectedLongClip())
        XCTAssertTrue(try recorder.append(Data(repeating: 42, count: 32_000)).isEmpty)
        XCTAssertFalse(recorder.takeRejectedLongClip())
        XCTAssertTrue(try recorder.append(silence).isEmpty)
        XCTAssertEqual(try recorder.append(speech + silence).count, 1)
    }

    func testCloudflareWrongScriptIsNotAnExecutableUtterance() async throws {
        let session = TranscriptionStub.session(cloudflare: true, wrongScript: true)
        let provider = try XCTUnwrap(CloudflareTranscription(accountID: String(repeating: "a", count: 32), language: "ar"))
        let recognizer = OpenRouterSpeechRecognizer(apiKey: "fake", model: .whisperTurbo, session: session,
                                                    makeSocket: { _ in fatalError("Not a live socket") }, cloudflare: provider)
        let recorder = EventRecorder(recognizer.events)
        try await recognizer.start(sampleRate: 16_000)
        recognizer.append(pcm16: speech + cloudflareSilence + speech + cloudflareSilence + speech + cloudflareSilence)
        try await eventually { recorder.finished }
        XCTAssertTrue(recorder.events.contains(.unclear))
        XCTAssertEqual(recorder.utterances, ["افتح Google"])
        XCTAssertEqual(recorder.failures.count, 1)
    }

    func testScribeModelsSendPCMAndCommitOnlyOnce() async throws {
        for model in [OpenRouterSpeechRecognizer.Model.scribeRealtime, .scribeLive] {
            let service = FakeSoniox { socket, _ in socket.reply(#"{"message_type":"session_started"}"#) }
            let recognizer = OpenRouterSpeechRecognizer(apiKey: "test", model: model, session: .shared,
                                                        makeSocket: { service.makeSocket($0) })
            let recorder = EventRecorder(recognizer.events)
            try await recognizer.start(sampleRate: 16_000)
            let socket = try XCTUnwrap(service.sockets.first)
            XCTAssertEqual(socket.request.url?.host, "openrouter.ai")
            XCTAssertEqual(socket.request.url?.path, "/api/alpha/realtime")
            let components = try XCTUnwrap(URLComponents(url: XCTUnwrap(socket.request.url), resolvingAgainstBaseURL: false))
            XCTAssertEqual(components.queryItems?.first { $0.name == "model" }?.value, model.rawValue)
            XCTAssertEqual(components.queryItems?.first { $0.name == "commit_strategy" }?.value, "vad")
            XCTAssertEqual(socket.request.value(forHTTPHeaderField: "Authorization"), "Bearer test")
            recognizer.append(pcm16: speech)
            try await eventually { socket.sent.count == 1 }
            let frame = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(socket.sentTexts[0].utf8)) as? [String: Any])
            XCTAssertEqual(frame["audio_base_64"] as? String, speech.base64EncodedString())
            XCTAssertEqual(frame["message_type"] as? String, "input_audio_chunk")
            socket.reply(#"{"message_type":"partial_transcript","text":"Go"}"#)
            socket.reply(#"{"message_type":"committed_transcript","text":" Go home "}"#)
            socket.reply(#"{"message_type":"committed_transcript_with_timestamps","text":"Go home"}"#)
            socket.reply(#"{"message_type":"committed_transcript","text":" "}"#)
            socket.reply(#"{"message_type":"auth_error","error":"sensitive contents"}"#)
            try await eventually { recorder.finished }
            XCTAssertEqual(recorder.partials, ["Go"])
            XCTAssertEqual(recorder.utterances, ["Go home"])
            XCTAssertEqual(recorder.failures.count, 1)
            XCTAssertFalse(recorder.failures[0].contains("sensitive contents"))
            XCTAssertTrue(socket.isClosed)
        }
    }

    func testDeniedLiveAccessExplainsNonLiveAlternative() async throws {
        let service = FakeSoniox { socket, _ in
            socket.disconnect(.init(httpStatus: 403, description: "Denied"))
        }
        let recognizer = OpenRouterSpeechRecognizer(apiKey: "test", model: .scribeLive, session: .shared,
                                                    makeSocket: { service.makeSocket($0) })
        do {
            try await recognizer.start(sampleRate: 16_000)
            XCTFail("Unexpected successful handshake")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("Realtime access"))
        }
        XCTAssertTrue(try XCTUnwrap(service.sockets.first).isClosed)
    }

    func testFileModelsUseTranscriptionRequestsAndSkipEmptyResults() async throws {
        for model in OpenRouterSpeechRecognizer.Model.allCases where !model.isLive {
            let session = TranscriptionStub.session()
            let recognizer = OpenRouterSpeechRecognizer(apiKey: "test", model: model, session: session,
                                                        makeSocket: { _ in fatalError("Unexpected live connection") })
            let recorder = EventRecorder(recognizer.events)
            try await recognizer.start(sampleRate: 16_000)
            recognizer.append(pcm16: speech + silence + speech + silence + speech + silence)
            try await eventually { recorder.finished }
            XCTAssertEqual(recorder.utterances, ["Go home"])
            XCTAssertTrue(recorder.partials.isEmpty)
            XCTAssertEqual(recorder.failures.count, 1)
            XCTAssertTrue(recorder.failures[0].contains("429"))
            let requests = TranscriptionStub.requests
            XCTAssertEqual(requests.count, 3)
            let request = try XCTUnwrap(requests.first)
            XCTAssertEqual(request.url?.absoluteString, "https://openrouter.ai/api/v1/audio/transcriptions")
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test")
            let stream = try XCTUnwrap(request.httpBodyStream ?? request.httpBody.map(InputStream.init(data:)))
            stream.open()
            defer { stream.close() }
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: stream) as? [String: Any])
            XCTAssertEqual(body["model"] as? String, model.rawValue)
            let input = try XCTUnwrap(body["input_audio"] as? [String: String])
            XCTAssertEqual(input["format"], "wav")
            let decoded = try XCTUnwrap(Data(base64Encoded: XCTUnwrap(input["data"])))
            XCTAssertEqual(decoded.dropFirst(44), speech + silence)
        }
    }

    func testStopWhileWaitingForTranscriptCancelsRequest() async throws {
        let session = TranscriptionStub.session(hang: true)
        let recognizer = OpenRouterSpeechRecognizer(apiKey: "test", model: .nova, session: session,
                                                    makeSocket: { _ in fatalError("Unexpected live connection") })
        let recorder = EventRecorder(recognizer.events)
        try await recognizer.start(sampleRate: 16_000)
        recognizer.append(pcm16: speech + silence)
        try await eventually { !TranscriptionStub.requests.isEmpty }
        await recognizer.stop()
        recognizer.append(pcm16: speech + silence)
        try await eventually { recorder.finished && TranscriptionStub.cancelled }
        XCTAssertEqual(TranscriptionStub.requests.count, 1)
        XCTAssertEqual(recorder.events, [])
    }
}

private final class TranscriptionStub: URLProtocol {
    private static let lock = NSLock()
    private static var received: [URLRequest] = []
    private static var hang = false
    private static var cloudflare = false
    private static var wrongScript = false
    private static var nova = false
    private static var nova400 = false
    private static var stopped = false

    static var requests: [URLRequest] { lock.withLock { received } }
    static var cancelled: Bool { lock.withLock { stopped } }

    static func session(hang: Bool = false, cloudflare: Bool = false, wrongScript: Bool = false, nova: Bool = false, nova400: Bool = false) -> URLSession {
        lock.withLock {
            received = []
            stopped = false
            self.hang = hang
            self.cloudflare = cloudflare
            self.wrongScript = wrongScript
            self.nova = nova
            self.nova400 = nova400
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [Self.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let index = Self.lock.withLock {
            Self.received.append(request)
            return Self.hang ? 0 : Self.received.count
        }
        guard index != 0 else { return }
        let rejectingArabic = Self.lock.withLock { Self.nova400 }
        let statusCode = rejectingArabic && index == 1 ? 400 : (index == 3 ? 429 : 200)
        let response = HTTPURLResponse(url: request.url!, statusCode: statusCode, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let body: String
        if rejectingArabic {
            body = index == 1
                ? #"{"success":false,"errors":[{"code":7003,"message":"Unsupported language"}]}"#
                : #"{"success":true,"result":{"results":{"channels":[{"alternatives":[{"transcript":"Open Google","confidence":0.99}]}]}}}"#
        } else if Self.lock.withLock({ Self.nova }) && request.url?.host == "api.deepgram.com" {
            body = index == 1
                ? #"{"results":{"channels":[{"alternatives":[{"transcript":"كلام غير واضح","confidence":0.3}]}]}}"#
                : #"{"results":{"channels":[{"alternatives":[{"transcript":"افتح جوجل","confidence":0.96}]}]}}"#
        } else if Self.lock.withLock({ Self.nova }) {
            body = index == 1
                ? #"{"success":true,"result":{"results":{"channels":[{"alternatives":[{"transcript":"كلام غير واضح","confidence":0.3}]}]}}}"#
                : #"{"success":true,"result":{"results":{"channels":[{"alternatives":[{"transcript":"افتح جوجل","confidence":0.96}]}]}}}"#
        } else if Self.lock.withLock({ Self.wrongScript }) {
            body = index == 1 ? #"{"success":true,"result":{"text":"αυτά αγουν"}}"# : #"{"success":true,"result":{"text":"افتح Google"}}"#
        } else if Self.lock.withLock({ Self.cloudflare }) {
            body = index == 1 ? #"{"success":true,"result":{"text":" "}}"# : #"{"success":true,"result":{"text":" افتح الكيبورد "}}"#
        } else {
            body = index == 1 ? #"{"text":" "}"# : #"{"text":" Go home "}"#
        }
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() { Self.lock.withLock { Self.stopped = true } }
}
