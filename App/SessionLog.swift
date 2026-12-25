import ActionModels
import Foundation
import StardiveProtocol

/// A local, bounded record of what the app's sessions did. Sensitive content is redacted before
/// storage: no API keys, no typed/dictated text bodies, no raw utterance content.
final class SessionLog: @unchecked Sendable {
    struct Entry: Codable, Sendable {
        let at: Double
        let line: String
    }

    private let lock = NSLock()
    private var lines: [Entry] = []
    private var taps: [String] = []
    private let limit = 400
    private let tapLimit = 20
    private let started = Date()
    private let fileURL: URL?
    private let persist: Bool

    init(fileURL: URL? = SessionLog.defaultFileURL(), persist: Bool = true) {
        self.fileURL = fileURL
        self.persist = persist
        if persist, let fileURL, let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode([Entry].self, from: data) {
            lines = Array(saved.suffix(limit))
        }
    }

    static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return base.appendingPathComponent("ALMASRI-DRIVE", isDirectory: true).appendingPathComponent("operation-log.json")
    }

    func add(_ line: String) {
        let safe = Self.redact(line)
        let entry = Entry(at: Date().timeIntervalSince(started), line: safe)
        lock.lock()
        lines.append(entry)
        if lines.count > limit { lines.removeFirst(lines.count - limit) }
        let snapshot = lines
        let fileURL = self.fileURL
        let persist = self.persist
        lock.unlock()
        guard persist, let fileURL else { return }
        Self.save(snapshot, to: fileURL)
    }

    var recent: [String] {
        lock.lock(); defer { lock.unlock() }
        return lines.map { String(format: "%7.2f  %@", $0.at, $0.line) }
    }

    var recentTaps: [String] {
        lock.withLock { Array(taps.reversed()) }
    }

    func clearTaps() {
        lock.withLock { taps.removeAll() }
    }

    func clear() {
        lock.lock()
        lines.removeAll()
        taps.removeAll()
        let fileURL = self.fileURL
        let persist = self.persist
        lock.unlock()
        guard persist, let fileURL else { return }
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// Keep this separate from the debug log: that log can contain transcripts and typed text.
    func recordTap(_ action: Action, on screen: Observation) {
        let x: Double, y: Double, target: String
        switch action {
        case .tap(let index):
            guard let element = screen.element(index), element.kind != "Key" else { return }
            x = element.centerX
            y = element.centerY
            let names = ["compose post", "new post", "add", "post", "send", "cancel", "done", "back", "search"]
            let name = names.contains(element.label.lowercased()) ? element.label : element.kind
            target = "\(name) #\(index)"
        case .tapPoint(let px, let py):
            guard !screen.keyboardVisible, !screen.elements.contains(where: { $0.kind == "Key" }) else { return }
            x = px
            y = py
            target = "Point"
        default:
            return
        }
        let age = max(0, Date().timeIntervalSince(screen.capturedAt))
        let line = String(format: "%@  •  %.0f, %.0f  •  %.1f s old", target, x, y, age)
        lock.withLock {
            taps.append(line)
            if taps.count > tapLimit { taps.removeFirst() }
        }
    }

    static func redact(_ line: String) -> String {
        var safe = line
        // Hide typed/dictated bodies from action lines.
        safe = replace(pattern: #"(?i)\btype\s+"[^"]*""#, in: safe, with: "type \"[redacted]\"")
        safe = replace(pattern: #"(?i)\btype\s+'[^']*'"#, in: safe, with: "type '[redacted]'")
        safe = replace(pattern: #"(?i)\bsay\s+"[^"]*""#, in: safe, with: "say \"[redacted]\"")
        safe = replace(pattern: #"(?i)\bquoted="[^"]*""#, in: safe, with: "quoted=\"[redacted]\"")
        // Redact common secret/token shapes.
        safe = replace(pattern: #"(?i)(sk-[A-Za-z0-9_\-]{8,}|Bearer\s+[A-Za-z0-9_\-\.]+|AIza[0-9A-Za-z\-_]{10,})"#, in: safe, with: "[redacted-secret]")
        safe = replace(pattern: #"[A-Za-z0-9_\-]{32,}"#, in: safe, with: "[redacted-token]")
        if safe.count > 500 { safe = String(safe.prefix(500)) + "…" }
        return safe
    }

    private static func replace(pattern: String, in text: String, with replacement: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: replacement)
    }

    private static func save(_ entries: [Entry], to fileURL: URL) {
        let directory = fileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(entries)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // Logging must never crash the app.
        }
    }
}

/// Records each call to `model`: how long it took and what it returned, or why it failed.
struct LoggedActionModel: ActionModel {
    let model: any ActionModel
    let log: SessionLog

    var name: String { model.name }

    func actions(for request: ModelRequest) -> AsyncThrowingStream<ModelEvent, Error> {
        let name = name
        let started = Date()
        let heard = request.sentenceUnfinished ? ", mid-sentence" : ""
        let size = "\(request.observation.elements.count) elements, \((request.observation.jpeg?.count ?? 0) / 1024) KB image\(heard)"
        return AsyncThrowingStream { continuation in
            let task = Task {
                var actions = 0
                var lines: [String] = []
                do {
                    for try await event in model.actions(for: request) {
                        switch event {
                        case .action(let action):
                            actions += 1
                            lines.append(SessionLog.redact(ActionLine.format(action)))
                        case .finished(let timing):
                            log.add("\(name): \(actions) actions, first token \(Int(timing.firstTokenMs)) ms, first action \(Int(timing.firstActionMs)) ms, total \(Int(timing.totalMs)) ms (\(size)): \(lines.joined(separator: " | "))")
                        }
                        continuation.yield(event)
                    }
                    continuation.finish()
                } catch {
                    let seconds = String(format: "%.2f", Date().timeIntervalSince(started))
                    let reason = (error as? LocalizedError)?.errorDescription ?? "\(error)"
                    log.add("\(name) failed after \(seconds) s with \(actions) actions: \(SessionLog.redact(reason)) (\(size))")
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Records how long each request to the phone took.
struct LoggedPhone: PhoneControl {
    let phone: any PhoneControl
    let log: SessionLog

    func observe(includeImage: Bool) async throws -> Observation {
        try await timed({ "look\(includeImage ? "" : ", elements only") (\($0.elements.count) elements)" }) {
            try await phone.observe(includeImage: includeImage)
        }
    }

    func perform(_ action: Action, decidedFrom observation: Observation) async throws {
        log.recordTap(action, on: observation)
        try await timed({ SessionLog.redact(ActionLine.format(action)) }) { try await phone.perform(action, decidedFrom: observation) }
    }

    func perform(taps: [Action], decidedFrom observation: Observation) async throws {
        for tap in taps { log.recordTap(tap, on: observation) }
        try await timed({ "\(taps.count) taps together" }) { try await phone.perform(taps: taps, decidedFrom: observation) }
    }

    private func timed<T>(_ what: (T) -> String, _ request: () async throws -> T) async throws -> T {
        let began = Date()
        func milliseconds() -> Int { Int(Date().timeIntervalSince(began) * 1000) }
        do {
            let result = try await request()
            log.add("  phone: \(what(result)) took \(milliseconds()) ms")
            return result
        } catch {
            log.add("  phone: a request failed after \(milliseconds()) ms: \(SessionLog.redact(String(describing: error)))")
            throw error
        }
    }
}
