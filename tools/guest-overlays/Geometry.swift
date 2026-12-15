// SPDX-License-Identifier: GPL-3.0-or-later
@_exported import GuestGeometry

extension CGRect {
    public init?(dictionaryRepresentation dictionary: CFDictionary) {
        var rect = CGRect()
        guard hasRectKeys(dictionary), CGRectMakeWithDictionaryRepresentation(dictionary, &rect) else { return nil }
        self = rect
    }
}

extension CGPath {
    public func flattened(threshold: CGFloat) -> CGPath {
        guard let path = CGPathCreateCopyByFlattening(self, threshold.native) else {
            fatalError("CoreGraphics could not flatten this path")
        }
        return path
    }
}
