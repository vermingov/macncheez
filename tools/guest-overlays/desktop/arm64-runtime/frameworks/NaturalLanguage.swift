// SPDX-License-Identifier: GPL-3.0-or-later
@_exported import GuestDSP

extension NLTagger {
    public func enumerateTags(in range: Range<String.Index>, unit: NLTokenUnit, scheme: NLTagScheme,
                              options: NLTaggerOptions, using body: (NLTag?, Range<String.Index>) -> Bool) {
        guard let utf8 = MCText(self) else { return }
        let text = String(cString: utf8)
        let start = range.lowerBound.utf16Offset(in: text)
        let end = range.upperBound.utf16Offset(in: text)
        guard start >= 0, start <= end, end <= text.utf16.count else { return }
        withoutActuallyEscaping(body) { apply in
            enumerateTags(in: MCTextRange(location: UInt(start), length: UInt(end - start)),
                          unit: unit, scheme: scheme, options: options) { tag, span, stop in
                guard span.location <= UInt(end), span.length <= UInt(end) - span.location else { return }
                let begin = String.Index(utf16Offset: Int(span.location), in: text)
                let finish = String.Index(utf16Offset: Int(span.location + span.length), in: text)
                if !apply(tag, begin..<finish) { stop.pointee = 1 }
            }
        }
    }
}
