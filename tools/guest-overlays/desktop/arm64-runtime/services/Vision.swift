// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import GuestVision

public enum BarcodeSymbology: Sendable, Hashable { case qr }

public struct BarcodeObservation: Sendable {
    public let payloadString: String?
    public let symbology: BarcodeSymbology
}

private enum ImageError: Error { case unreadable, unsupportedImage }

public protocol ImageProcessingRequest {
    associatedtype Result
    func process(_ image: CGImage, orientation: CGImagePropertyOrientation?) throws -> Result
}

extension ImageProcessingRequest {
    public func perform(on image: CGImage, orientation: CGImagePropertyOrientation? = nil) async throws -> Result {
        try Task.checkCancellation()
        return try process(image, orientation: orientation)
    }

    public func perform(on url: URL, orientation: CGImagePropertyOrientation? = nil) async throws -> Result {
        try Task.checkCancellation()
        guard url.isFileURL, let image = url.path.withCString({ mcCopyImage($0) }) else {
            throw ImageError.unreadable
        }
        return try process(image, orientation: orientation)
    }
}

public struct DetectBarcodesRequest: ImageProcessingRequest, Sendable {
    public enum Revision: Sendable { case revision1 }
    public let revision: Revision
    public var symbologies: [BarcodeSymbology] = [.qr]
    public init(_ revision: Revision? = nil) { self.revision = revision ?? .revision1 }

    public func process(_ image: CGImage, orientation: CGImagePropertyOrientation?) throws -> [BarcodeObservation] {
        guard symbologies.isEmpty || symbologies.contains(.qr) else { return [] }
        // quirc detects rotation itself. The decoder also retries mirrored grids.
        var results = [BarcodeObservation]()
        let success = mcScanQR(image) { bytes, count in
            let data = UnsafeBufferPointer(start: bytes, count: Int(count))
            results.append(BarcodeObservation(payloadString: String(validating: data, as: UTF8.self), symbology: .qr))
        }
        guard success else { throw ImageError.unsupportedImage }
        return results
    }
}
