// SPDX-License-Identifier: GPL-3.0-or-later
import AVFoundation
import GuestMedia
import GuestShaders
import Foundation
import _Concurrency

@main struct CheckAsset {
    static func main() async throws {
        let input = URL(fileURLWithPath: CommandLine.arguments[1])
        let output = URL(fileURLWithPath: CommandLine.arguments[2])
        let asset = AVURLAsset(url: input._bridgeToObjectiveC(), options: nil)
        let time: CMTime = try await asset.load(.duration)
        precondition(time.value > 0 && time.timescale > 0)
        let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough)!
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await session.export(to: output, as: guestMPEG4())
        }
        do {
            try await cancelled.value
            preconditionFailure("Export ignored cancellation")
        } catch is CancellationError {}
        try await session.export(to: output, as: guestMPEG4())
        let result = AVURLAsset(url: output._bridgeToObjectiveC(), options: nil)
        let after: CMTime = try await result.load(.duration)
        precondition(time.value * Int64(after.timescale) == after.value * Int64(time.timescale))
        do {
            try await session.export(to: output, as: guestMPEG4())
            preconditionFailure("Replaced an existing export")
        } catch AssetError.exportFailed {}
        print("AVFoundation loaded duration, exported an MP4 and rejected an existing destination")
    }
}
