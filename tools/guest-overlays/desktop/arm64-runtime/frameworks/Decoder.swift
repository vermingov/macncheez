// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

private let key = CodingUserInfoKey(rawValue: "org.macncheez.plist.configuration")!
private struct Configured<T: DecodableWithConfiguration>: Decodable {
    let value: T
    init(from decoder: Decoder) throws {
        guard let config = decoder.userInfo[key] as? T.DecodingConfiguration else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                     debugDescription: "Missing plist configuration"))
        }
        value = try T(from: decoder, configuration: config)
    }
}

extension PropertyListDecoder {
    // Bridge the public generic dispatch entry on older Foundation builds.
    // Keep configuration per call so concurrent decodes never share state.
    @_silgen_name("$s10Foundation19PropertyListDecoderC6decode_4from13configurationxxm_AA4DataV21DecodingConfigurationQztKAA013DecodableWithJ0RzlFTj")
    public func decode<T: DecodableWithConfiguration>(_ type: T.Type, from data: Data,
                                                       configuration: T.DecodingConfiguration) throws -> T {
        let local = PropertyListDecoder()
        local.userInfo = self.userInfo
        local.userInfo[key] = configuration as Any
        return try local.decode(Configured<T>.self, from: data).value
    }
}
