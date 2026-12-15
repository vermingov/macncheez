// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import GuestBundle
import GuestLocales

@_cdecl("checkLanguages")
public func checkLanguages(_ bundle: NSBundle) -> Int32 {
    let english = Locale.Language(identifier: "en")
    let danish = Locale.Language(identifier: "da")
    func lookup(_ key: String, _ locales: [Locale.Language], _ fallback: String? = nil,
                table: String? = nil) -> String {
        bundle.localizedString(forKey: key, value: fallback, table: table, localizations: locales)
    }
    guard lookup("hello", [danish, english]) == "Hej verden" else { return 1 }
    guard lookup("hello", [english, danish]) == "Hello world" else { return 2 }
    guard lookup("hello", [danish], table: "Menu") == "Åbn" else { return 3 }
    guard lookup("unknown", [danish], "Søg") == "Søg" else { return 4 }
    guard lookup("absent", [english]) == "absent" else { return 5 }
    guard lookup("hello", [], "Default") == "Default" else { return 6 }
    guard lookup("hello", []) == "hello" else { return 7 }
    return 0
}
