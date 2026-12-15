// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import SwiftUI
import GuestPreferences
import UIAdditions

private enum Choice: String { case alpha, beta = "Bølgen" }

@_cdecl("checkStorage")
public func checkStorage(_ store: NSUserDefaults) -> Int32 {
    let flag = AppStorage(wrappedValue: true, "flag", store: store)
    let ratio = AppStorage(wrappedValue: 1.25, "ratio", store: store)
    let choice = AppStorage(wrappedValue: Choice.alpha, "choice", store: store)
    guard flag.wrappedValue, ratio.wrappedValue == 1.25, choice.wrappedValue == .alpha else { return 1 }
    flag.projectedValue.wrappedValue = false
    ratio.wrappedValue = 2.5
    choice.projectedValue.wrappedValue = .beta
    guard !flag.wrappedValue, ratio.projectedValue.wrappedValue == 2.5,
          choice.wrappedValue == .beta else { return 2 }
    store.setObject(preferenceString("unknown"), forKey: preferenceString("choice"))
    store.removeObject(forKey: preferenceString("flag"))
    guard flag.wrappedValue, choice.wrappedValue == .alpha else { return 3 }

    var attributes = AttributeContainer()
    typealias Key = AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute
    typealias Native = AttributeScopes.OpenSwiftUIAttributes.ForegroundColorAttribute
    attributes[Key.self] = Color.red
    guard attributes[Native.self] == .red else { return 4 }
    attributes[Native.self] = Color.blue
    guard attributes[Key.self] == .blue else { return 5 }
    return 0
}
