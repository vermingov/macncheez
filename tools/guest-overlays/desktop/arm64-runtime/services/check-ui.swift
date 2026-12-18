// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import UIAdditions

@main struct CheckUI {
    static func main() {
        let header = AccessibilityTraits.isHeader
        precondition(!header.isEmpty && !header.contains(.isSelected))
        precondition(AccessibilityChildBehavior.combine != .ignore)
        var env = EnvironmentValues()
        precondition(env.isFocusEffectEnabled)
        env.isFocusEffectEnabled = false
        precondition(!env.isFocusEffectEnabled)
        let view = EmptyView().accessibilityAddTraits(header)
            .accessibilityElement(children: .combine)
            .onContinuousHover(coordinateSpace: .global) { _ in }
            .focusEffectDisabled().allowsWindowActivationEvents(false)
        withExtendedLifetime(view) { print("PASS SwiftUI accessibility, hover, activation and focus modifiers") }
    }
}
