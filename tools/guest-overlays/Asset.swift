// SPDX-License-Identifier: GPL-3.0-or-later
@_exported import GuestAsset
import GuestMedia
import GuestShaders
import Foundation
import _Concurrency

public class AVPartialAsyncProperty<Root> {}
public final class AVAsyncProperty<Root, Value>: AVPartialAsyncProperty<Root> {
    fileprivate let read: (Root) async throws -> Value
    fileprivate init(_ read: @escaping (Root) async throws -> Value) { self.read = read }
}
public enum AssetError: Error { case unreadable, unsupported, exportFailed }

extension AVPartialAsyncProperty where Root: AVAsset {
    public static var duration: AVAsyncProperty<Root, CMTime> {
        AVAsyncProperty { asset in
            try await withCheckedThrowingContinuation { continuation in
                loadAssetDuration(asset) { time, valid in
                    if valid { continuation.resume(returning: time) }
                    else { continuation.resume(throwing: AssetError.unreadable) }
                }
            }
        }
    }
}

extension AVAsynchronousKeyValueLoading {
    public func load<Value>(_ property: AVAsyncProperty<Self, Value>,
                            isolation: isolated (any Actor)? = #isolation) async throws -> Value {
        try Task.checkCancellation()
        let value = try await property.read(self)
        try Task.checkCancellation()
        return value
    }
}

extension AVAssetExportSession {
    @nonobjc
    public func export(to url: URL, as fileType: AVFileType,
                       isolation: isolated (any Actor)? = #isolation) async throws {
        try Task.checkCancellation()
        guard let task = DarlingExportTask() else { throw AssetError.exportFailed }
        let status: Int32 = await withTaskCancellationHandler(operation: {
            await withCheckedContinuation { continuation in
                task.start(self, url: url._bridgeToObjectiveC(), type: fileType) { status in
                    continuation.resume(returning: status)
                }
            }
        }, onCancel: { task.cancel() })
        switch status {
        case 0: return
        case -3: throw CancellationError()
        case -2: throw AssetError.unsupported
        default: throw AssetError.exportFailed
        }
    }
}
