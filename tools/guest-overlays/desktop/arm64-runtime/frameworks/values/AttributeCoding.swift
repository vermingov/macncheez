// SPDX-License-Identifier: GPL-3.0-or-later
// Delegate keyed archives to guest Foundation, always requiring secure coding.
// Use the requested class when decoding, with no top-level untyped fallback.
extension EncodableAttributedStringKey where Value: NSObject & NSSecureCoding {
    public static func encode(_ value: Value, to encoder: Encoder) throws {
        let archive = try NSKeyedArchiver.encodeSecure(value, required: 1)
        var container = encoder.singleValueContainer()
        try container.encode(Data._unconditionallyBridgeFromObjectiveC(archive))
    }
}
extension DecodableAttributedStringKey where Value: NSObject & NSSecureCoding {
    public static func decode(from decoder: Decoder) throws -> Value {
        let container = try decoder.singleValueContainer()
        let bytes = try container.decode(Data.self)
        guard let value = try NSKeyedUnarchiver.unarchivedObject(ofClass: Value.self, from: bytes) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid attributed value")
        }
        return value
    }
}
