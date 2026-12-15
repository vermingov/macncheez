// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestPointerTest
import GuestDrawing
import GuestRendererTest
import SwiftUI
import UIAdditions

private func mount<S: PrimitiveButtonStyle>(_ style: S, enabled: Bool = true) {
    var count = 0
    let button = Button("Open") { count += 1 }
        .buttonStyle(style).buttonBorderShape(.capsule).environment(\.isEnabled, enabled)
    let host = NSHostingView(rootView: button)
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 128, height: 64))
    let window = attachPanel(host)
    defer { withExtendedLifetime(window) {} }
    host.layout()
    window.resetCursorRects()
    let center = CGPoint(x: 64, y: 32)
    if style is LinkButtonStyle {
        precondition(checkTracking(host, 0, center) == 1)
    } else {
        let surface = findChild(host, DarlingDrawingSurface.self) as! DarlingDrawingSurface
        precondition(drawPixels(surface) > 20)
    }
    let recognizers = tapHostedView(host, center)
    host.layout()
    precondition(recognizers > 0 && count == (enabled ? 1 : 0))
}
private struct RoleProbe: PrimitiveButtonStyle {
    let record: (ButtonRole?) -> Void
    func makeBody(configuration: Configuration) -> some View {
        record(configuration.role)
        return configuration.label.onTapGesture(count: 1) { configuration.trigger() }
    }
}

@main struct CheckButtons {
    static func main() {
        initializeApp()
        mount(LinkButtonStyle())
        mount(DefaultButtonStyle())
        mount(BorderedButtonStyle(), enabled: false)
        mount(GlassProminentButtonStyle())
        var role: ButtonRole?
        var hits = 0
        let remove = Button("Remove", role: .destructive) { hits += 1 }
            .buttonSizing(.flexible)
            .buttonStyle(RoleProbe { role = $0 })
        let host = NSHostingView(rootView: remove)
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 128, height: 64))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        precondition(role == .destructive)
        precondition(tapHostedView(host, CGPoint(x: 64, y: 32)) > 0)
        precondition(hits == 1)
        let localized = Button(LocalizedStringKey(stringLiteral: "Open")) { hits += 1 }
        let localizedHost = NSHostingView(rootView: localized)
        localizedHost.frame = host.frame
        let localizedWindow = attachPanel(localizedHost)
        defer { withExtendedLifetime(localizedWindow) {} }
        localizedHost.layout()
        precondition(tapHostedView(localizedHost, CGPoint(x: 64, y: 32)) > 0)
        precondition(hits == 2)
        print("SwiftUI button styles, link cursor, backgrounds, disabled action and role propagation passed")
    }
}
