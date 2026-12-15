// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestPreferences
import SwiftUI
import UIAdditions

private final class Probe {
    var values: [Double] = []
    var change: ((Double) -> Void)?
}
private struct Target: View {
    @AppStorage("level") private var inherited = 0.0
    @AppStorage private var explicit: Double
    let probe: Probe
    init(store: NSUserDefaults, probe: Probe) {
        _explicit = AppStorage(wrappedValue: -1, "level", store: store)
        self.probe = probe
    }
    var body: some View {
        probe.values = [inherited, explicit]
        let inheritedBinding = $inherited
        probe.change = { inheritedBinding.wrappedValue = $0 }
        return Color.blue
    }
}
@main struct CheckDefaultStorage {
    static func main() {
        initializeApp()
        let key = preferenceString("level")
        let outer = NSUserDefaults(suiteName: NSUUID().uuidString())
        let inner = NSUserDefaults(suiteName: NSUUID().uuidString())
        let fixed = NSUserDefaults(suiteName: NSUUID().uuidString())
        defer { for store in [outer, inner, fixed] { store.removeObject(forKey: key) } }
        outer.setDouble(1.0, forKey: key)
        inner.setDouble(2.0, forKey: key)
        fixed.setDouble(3.0, forKey: key)
        let probe = Probe()
        let content = Target(store: fixed, probe: probe).defaultAppStorage(inner).defaultAppStorage(outer)
        let host = NSHostingView(rootView: content)
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 100, height: 40))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        precondition(probe.values == [2,3])
        probe.change!(7)
        precondition(inner.double(forKey: key) == 7)
        precondition(outer.double(forKey: key) == 1 && fixed.double(forKey: key) == 3)
        print("AppStorage inherited the nearest store and preserved explicit store bindings")
    }
}
