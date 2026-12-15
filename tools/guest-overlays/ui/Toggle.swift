// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import SwiftUI

private struct Checkbox: NSViewRepresentable {
    let configuration: ToggleStyleConfiguration
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingCheckbox {
        DarlingCheckbox(frame: CGRect())
    }
    func updateNSView(_ view: DarlingCheckbox, context: NSViewRepresentableContext<Self>) {
        view.bindValue({ configuration.isMixed ? -1 : (configuration.isOn ? 1 : 0) },
                       change: { configuration.isOn.toggle() }, enabled: context.environment.isEnabled)
    }
    static func dismantleNSView(_ view: DarlingCheckbox, coordinator: ()) {
        view.bindValue(nil, change: nil, enabled: false)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingCheckbox,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: 18, height: 18)
    }
}

public struct CheckboxToggleStyle: ToggleStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        EnvironmentReader { env in
            let label = configuration.label.onTapGesture(count: 1) {
                if env.isEnabled { configuration.isOn.toggle() }
            }
            return Grid(horizontalSpacing: CGFloat(4)) {
                GridRow { TupleView((Checkbox(configuration: configuration), label)) }
            }
        }
    }
}
public struct ButtonToggleStyle: ToggleStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        let selection = SelectionBackground { configuration.isOn || configuration.isMixed }
        return Button(action: { configuration.isOn.toggle() }) { configuration.label }
            .buttonStyle(BorderedButtonStyle())
            .background(selection, alignment: .center)
    }
}
