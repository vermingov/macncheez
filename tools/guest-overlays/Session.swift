// SPDX-License-Identifier: GPL-3.0-or-later
import _Concurrency

// The cancellation handler can run before task creation. All accesses to
// the two mutable fields are protected by the lock. Calling Foundation
// outside the lock lets a completion arrive synchronously.
private final class PendingTransfer: @unchecked Sendable {
    private let lock = NSLock()
    private var task: NSURLSessionTask?
    private var cancelled = false

    func start(_ item: NSURLSessionTask) {
        lock.lock()
        task = item
        let stop = cancelled
        lock.unlock()
        if stop { item.cancel() } else { item.resume() }
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let current = task
        lock.unlock()
        current?.cancel()
    }
}

extension NSURLSession {
    @nonobjc
    public func data(for request: URLRequest, delegate: NSURLSessionTaskDelegate? = nil)
        async throws -> (Data, NSURLResponse) {
        let pending = PendingTransfer()
        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                let task = guestTask(request._bridgeToObjectiveC()) { bytes, response, error in
                    guard error == nil, let bytes, let response else {
                        continuation.resume(throwing: _convertNSErrorToError(error))
                        return
                    }
                    continuation.resume(returning: (Data(referencing: bytes), response))
                }
                if let delegate { task.delegate = delegate }
                pending.start(task)
            }
        }, onCancel: { pending.cancel() })
    }
}
