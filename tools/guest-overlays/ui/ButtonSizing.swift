// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import SwiftUI

public struct ButtonSizing: Equatable, Sendable {
    private enum Mode: Sendable { case automatic, fitted, flexible }
    private let mode: Mode
    public static var automatic: Self { Self(mode: .automatic) }
    public static var fitted: Self { Self(mode: .fitted) }
    public static var flexible: Self { Self(mode: .flexible) }
}

private enum ButtonSizingKey: EnvironmentKey {
    static var defaultValue: ButtonSizing { .automatic }
}
extension EnvironmentValues {
    public var buttonSizing: ButtonSizing {
        get { self[ButtonSizingKey.self] }
        set { self[ButtonSizingKey.self] = newValue }
    }
}

private protocol FlexibleButton {
    func expanded() -> AnyView
}
extension Button: FlexibleButton {
    // The pinned implementation attaches the action directly to the label.
    // Expand that label, keeping the hit region and the layout together.
    fileprivate func expanded() -> AnyView {
        AnyView(SwiftUI.Button(action: action) {
            label.frame(minWidth: CGFloat(0), idealWidth: nil, maxWidth: CGFloat(.infinity),
                        minHeight: nil, idealHeight: nil, maxHeight: nil, alignment: .center)
        })
    }
}
extension View {
    public func buttonSizing(_ sizing: ButtonSizing) -> some View {
        let button = sizing == .flexible ? self as? any FlexibleButton : nil
        return (button?.expanded() ?? AnyView(self)).environment(\.buttonSizing, sizing)
    }
}
