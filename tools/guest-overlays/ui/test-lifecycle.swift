// SPDX-License-Identifier: GPL-3.0-or-later
import GuestLifecycleTest
import GuestPanels
import SwiftUI
import UIAdditions

@main
struct MenuApplication: App {
    @NSApplicationDelegateAdaptor(TestDelegate.self) private var delegate

    var body: some Scene {
        let visible = Binding(get: { menuInserted() }, set: { _ in })
        let scene = MenuBarExtra(LocalizedStringKey(stringLiteral: "Lifecycle"), isInserted: visible) {
            Button(action: { recordMenuAction() }) { Text(verbatim: "Ready") }
        }
        markBody(delegate, scene.registration)
        return SceneBuilder.buildBlock(scene)
    }
}
