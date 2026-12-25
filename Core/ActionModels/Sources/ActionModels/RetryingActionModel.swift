import Foundation
import StardiveProtocol

/// Asks `model` again when its reply held no action.
///
/// A fast model that sometimes answers with nothing (inkling-2-small does on about one look in
/// six) is still quicker asked twice than a slower model asked once. Only `badReply` failures
/// before the first action are retried: rate limits, timeouts and network errors go straight
/// to the caller, which may fall back to another model. The events, including `.finished`, are
/// those of the attempt that answered.
public struct RetryingActionModel: ActionModel {
    public let model: any ActionModel
    /// Extra attempts after the first.
    public let retries: Int
    /// Optional differently configured instance of the same provider, used only after an empty reply.
    public let recovery: (any ActionModel)?

    public var name: String { model.name }

    public init(_ model: any ActionModel, retries: Int = 1, recovery: (any ActionModel)? = nil) {
        self.model = model
        self.retries = max(0, retries)
        self.recovery = recovery
    }

    public func actions(for request: ModelRequest) -> AsyncThrowingStream<ModelEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await run(request) { continuation.yield($0) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func run(_ request: ModelRequest, emit: (ModelEvent) -> Void) async throws {
        var attempt = 0
        while true {
            var emittedAction = false
            do {
                try Task.checkCancellation()
                let attemptModel = attempt == 0 ? model : (recovery ?? model)
                for try await event in attemptModel.actions(for: request) {
                    if case .action = event { emittedAction = true }
                    emit(event)
                }
                try Task.checkCancellation()
                return
            } catch ActionModelError.badReply(let reason) {
                guard !emittedAction, attempt < retries, !Task.isCancelled else {
                    throw ActionModelError.badReply(reason)
                }
                attempt += 1
            }
        }
    }
}
