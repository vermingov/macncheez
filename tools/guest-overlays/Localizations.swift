// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import GuestBundle

private func text(_ string: String) -> NSString {
    var copy = string
    return copy.withUTF8 { GuestString($0.baseAddress, UInt($0.count)) }
}

extension NSBundle {
    @_silgen_name("$sSo8NSBundleC10FoundationE15localizedString6forKey5value5table13localizationsS2S_SSSgAISayAC6LocaleV8LanguageVGtF")
    public func localizedString(forKey key: String, value: String?, table: String?,
                                localizations: [Locale.Language]) -> String {
        guard !localizations.isEmpty, let preferences = GuestLanguages() else {
            return value.flatMap { $0.isEmpty ? nil : $0 } ?? key
        }
        for language in localizations {
            preferences.append(text(language.components.identifier))
        }
        let result = GuestLookup(self, text(key), value.map(text), table.map(text), preferences)
        return withExtendedLifetime(result) {
            let buffer = UnsafeBufferPointer(start: GuestUTF8(result), count: Int(GuestLength(result)))
            return String(decoding: buffer, as: UTF8.self)
        }
    }
}
