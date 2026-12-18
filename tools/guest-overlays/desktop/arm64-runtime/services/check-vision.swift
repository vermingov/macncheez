// SPDX-License-Identifier: GPL-3.0-or-later
import Vision
import GuestVision
import Foundation

@main struct CheckVision {
    static func main() async throws {
        var request = DetectBarcodesRequest()
        request.symbologies = [.qr]
        let path = "/usr/share/macncheez/check-vision.png"
        let results = try await request.perform(on: URL(fileURLWithPath: path))
        precondition(results.count == 1 && results[0].payloadString == "macncheez QR 42")
        let image = path.withCString { mcCopyImage($0) }!
        let second = try await request.perform(on: image)
        precondition(second.count == 1 && second[0].payloadString == results[0].payloadString)
        let tiff = try await request.perform(on: URL(fileURLWithPath: "/usr/share/macncheez/check-vision.tiff"))
        precondition(tiff.count == 1 && tiff[0].payloadString == results[0].payloadString)
        print("PASS QR payload from PNG, LZW TIFF and CGImage")
    }
}
