// SPDX-License-Identifier: GPL-3.0-or-later
import GuestIDNA

@_silgen_name("finishComponents")
private func finish(_ result: UnsafeMutableRawPointer, _ input: borrowing String)

private func isHex(_ byte: UInt8) -> Bool {
    (48...57).contains(byte) || (65...70).contains(byte) || (97...102).contains(byte)
}

private func appendEscaped(_ bytes: ArraySlice<UInt8>, to output: inout String) {
    let hex = Array("0123456789ABCDEF".utf8)
    for index in bytes.indices {
        let c = bytes[index]
        let escape = c == 37 && index + 2 < bytes.endIndex &&
            isHex(bytes[index + 1]) && isHex(bytes[index + 2])
        switch c {
        case 33, 35, 36, 38...59, 61, 63...91, 93, 95, 97...122, 126:
            output.unicodeScalars.append(Unicode.Scalar(c))
        default:
            if escape {
                output.append("%")
            } else {
                output.append("%")
                output.unicodeScalars.append(Unicode.Scalar(hex[Int(c >> 4)]))
                output.unicodeScalars.append(Unicode.Scalar(hex[Int(c & 15)]))
            }
        }
    }
}

private func authorityHost(_ bytes: [UInt8]) -> Range<Int>? {
    var start = 0
    if let colon = bytes.firstIndex(of: 58),
       !bytes[..<colon].contains(where: { $0 == 47 || $0 == 63 || $0 == 35 }) {
        start = colon + 1
    }
    guard bytes[start...].starts(with: [47, 47]) else { return nil }
    start += 2
    let end = bytes[start...].firstIndex { $0 == 47 || $0 == 63 || $0 == 35 } ?? bytes.count
    if let at = bytes[start..<end].lastIndex(of: 64) { start = at + 1 }
    guard start < end, bytes[start] != 91 else { return nil }
    return start..<(bytes[start..<end].firstIndex(of: 58) ?? end)
}

@_silgen_name("encodeComponents")
func encodeComponents(_ result: UnsafeMutableRawPointer, _ input: borrowing String) {
    let bytes = Array(input.utf8)
    var output = ""
    if let range = authorityHost(bytes), bytes[range].contains(where: { $0 >= 128 }) {
        var host = String(decoding: bytes[range], as: UTF8.self)
        let ascii = host.withUTF8 { text -> String? in
            guard let base = text.baseAddress, let converted = asciiHost(base, text.count) else { return nil }
            defer { releaseHost(converted) }
            return String(cString: converted)
        }
        guard let ascii else {
            // The strict parser rejects invalid internationalized hostnames.
            finish(result, input)
            return
        }
        appendEscaped(bytes[..<range.lowerBound], to: &output)
        output += ascii
        appendEscaped(bytes[range.upperBound...], to: &output)
    } else {
        appendEscaped(bytes[...], to: &output)
    }
    finish(result, output)
}
