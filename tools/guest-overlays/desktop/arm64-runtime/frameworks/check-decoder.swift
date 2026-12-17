// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import GuestDecoder

struct Example: DecodableWithConfiguration {
    let value: Int
    init(from decoder: Decoder, configuration: Int) throws {
        let numbers = try [Int](from: decoder)
        value = (numbers.first ?? 0) + configuration
    }
}
@main struct Check {
    static func main() throws {
        let source = "<plist version=\"1.0\"><array><integer>39</integer></array></plist>"
        let decoder = PropertyListDecoder()
        let bytes = Array(source.utf8)
        let data = bytes.withUnsafeBytes { Data(bytes: $0.baseAddress!, count: $0.count) }
        let decoded = try decoder.decode(Example.self, from: data, configuration: 3)
        precondition(decoded.value == 42 && decoder.userInfo.isEmpty)
        let invalid = bytes.withUnsafeBytes { Data(bytes: $0.baseAddress!, count: 2) }
        do {
            _ = try decoder.decode(Example.self, from: invalid, configuration: 0)
            fatalError("accepted a truncated property list")
        } catch { }
        precondition(URLResourceValues().isApplication == nil)
        print("Foundation configured decoding and absent resource key passed")
    }
}
