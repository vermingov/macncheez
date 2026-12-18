// SPDX-License-Identifier: GPL-3.0-or-later
import GuestGeometry
import Foundation
import GuestWeb


@_silgen_name("$s10Foundation22_convertNSErrorToErrorys0E0_pSo0C0CSgF")
private func convertError(_ value: NSError?) -> any Error
extension WKPDFConfiguration {
    @MainActor public var rect: CGRect? {
        get {
            var bounds = CGRect()
            return MCGetPDFRect(self, &bounds) ? bounds : nil
        }
        set {
            if var bounds = newValue { MCSetPDFRect(self, &bounds) }
            else { MCSetPDFRect(self, nil) }
        }
    }
}

private enum PDFError: Error { case noData }

extension WKWebView {
    @MainActor public func pdf(configuration: WKPDFConfiguration = WKPDFConfiguration()) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            MCPDF(self, configuration) { bytes, length, error in
                if let error {
                    continuation.resume(throwing: convertError(error))
                } else if let bytes, length > 0 {
                    continuation.resume(returning: Data(bytes: bytes, count: length))
                } else if length == 0 {
                    var byte: UInt8 = 0
                    continuation.resume(returning: Data(bytes: &byte, count: 0))
                } else {
                    continuation.resume(throwing: PDFError.noData)
                }
            }
        }
    }

    @MainActor public func callAsyncJavaScript(_ functionBody: String, arguments: [String: Any] = [:],
                                               in frame: WKFrameInfo? = nil,
                                               contentWorld: WKContentWorld) async throws -> Any? {
        try await withCheckedThrowingContinuation { continuation in
            MCJavaScript(self, functionBody as AnyObject, arguments as AnyObject, frame, contentWorld) { value, error in
                if let error { continuation.resume(throwing: convertError(error)) }
                else { continuation.resume(returning: value) }
            }
        }
    }
}
