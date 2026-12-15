// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestAccessibility
import GuestPanels
import GuestPreferences
import SwiftUI
import UIAdditions

private func mount<V: View>(_ root: V, check: (DarlingAccessibilityGroup) -> Void) {
    let host = NSHostingView(rootView: root)
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 240, height: 130))
    let window = attachPanel(host)
    defer { withExtendedLifetime(window) {} }
    host.layout()
    let group = findChild(host, DarlingAccessibilityGroup.self) as! DarlingAccessibilityGroup
    group.layout()
    check(group)
}
private func label(_ value: NSView) -> String? {
    guard let text = (value as? DarlingAccessibilitySurface)?.accessibilityLabel ?? (value as? DarlingAccessibilityGroup)?.accessibilityLabel() else { return nil }
    return withExtendedLifetime(text) { String(cString: preferenceUTF8(text)) }
}
@main struct CheckGroups {
    static func main() {
        initializeApp()
        var steps = 0
        let child = Text(verbatim: "More").accessibilityLabel("Level")
            .accessibilityValue("One").accessibilityAdjustableAction { steps += $0 == .increment ? 1 : -1 }
        let root = Grid { TupleView((Text(verbatim: "Audio"), child)) }
        mount(root.accessibilityElement(children: .ignore)) { group in
            precondition(group.isAccessibilityElement() != 0 && group.accessibilityChildren().count() == 0)
            precondition(label(group) == nil && group.accessibilityPerformIncrement() == 0)
        }
        mount(root.accessibilityElement(children: .contain)) { group in
            let children = group.accessibilityChildren()
            precondition(children.count() == 2)
            precondition(label(children.object(at: 0)) == "Audio")
            precondition(label(children.object(at: 1)) == "Level")
        }
        mount(root.accessibilityElement(children: .combine)) { group in
            precondition(group.accessibilityChildren().count() == 0)
            precondition(label(group) == "Audio, Level")
            precondition(group.accessibilityPerformIncrement() != 0 && steps == 1)
        }
        mount(Text(verbatim: "Visible").accessibilityRepresentation { child }) { group in
            precondition(group.semanticHost!.isHidden() != 0 && group.displayHost!.isHidden() == 0)
            let children = group.accessibilityChildren()
            precondition(children.count() == 1 && label(children.object(at: 0)) == "Level")
        }
        print("SwiftUI grouped children, merged labels, forwarded adjustment and hidden representation passed")
    }
}
