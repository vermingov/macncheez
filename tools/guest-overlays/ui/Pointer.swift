// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import SwiftUI

public struct PointerStyle: Hashable, Sendable {
    private enum Style: Hashable, Sendable {
        case arrow, link, text, vertical, selection, open, closed
    }
    private let style: Style
    public static var `default`: Self { Self(style: .arrow) }
    public static var link: Self { Self(style: .link) }
    public static var horizontalText: Self { Self(style: .text) }
    public static var verticalText: Self { Self(style: .vertical) }
    public static var rectSelection: Self { Self(style: .selection) }
    public static var grabIdle: Self { Self(style: .open) }
    public static var grabActive: Self { Self(style: .closed) }
    fileprivate var cursor: NSCursor {
        switch style {
        case .arrow: NSCursor.arrow()
        case .link: NSCursor.pointingHand()
        case .text: NSCursor.iBeam()
        case .vertical: NSCursor.iBeamCursorForVerticalLayout()
        case .selection: NSCursor.crosshair()
        case .open: NSCursor.openHand()
        case .closed: NSCursor.closedHand()
        }
    }
}

@frozen public enum HoverPhase {
    case active(CGPoint)
    case ended
}

private final class SpaceOrigin {
    weak var view: NSView?
}
private enum Origins: EnvironmentKey {
    static var defaultValue: [CoordinateSpace: SpaceOrigin] { [:] }
}
extension EnvironmentValues {
    fileprivate var hoverOrigins: [CoordinateSpace: SpaceOrigin] {
        get { self[Origins.self] }
        set { self[Origins.self] = newValue }
    }
}

public struct _CoordinateSpaceModifier: ViewModifier {
    fileprivate let name: CoordinateSpace
    private let origin = SpaceOrigin()
    fileprivate init(_ name: CoordinateSpace) { self.name = name }
    public func body(content: _ViewModifier_Content<Self>) -> some View {
        content.transformEnvironment(\.hoverOrigins) { $0[name] = origin }
            .overlay(TrackingLayer(origin: origin), alignment: .center)
    }
}

extension View {
    public func coordinateSpace(_ space: NamedCoordinateSpace) -> some View {
        modifier(_CoordinateSpaceModifier(space.coordinateSpace))
    }
    public func pointerStyle(_ style: PointerStyle?) -> some View {
        overlay(TrackingLayer(style: style), alignment: .center)
    }
    public func onHover(perform action: @escaping (Bool) -> Void) -> some View {
        overlay(TrackingLayer(enter: action), alignment: .center)
    }
    public func onContinuousHover<Space: CoordinateSpaceProtocol>(
        coordinateSpace: Space = .local, perform action: @escaping (HoverPhase) -> Void
    ) -> some View {
        overlay(TrackingLayer(space: coordinateSpace.coordinateSpace, move: action), alignment: .center)
    }
}

private struct TrackingLayer: NSViewRepresentable {
    var style: PointerStyle?
    var origin: SpaceOrigin?
    var enter: ((Bool) -> Void)?
    var space: CoordinateSpace = .local
    var move: ((HoverPhase) -> Void)?

    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingTrackingSurface {
        DarlingTrackingSurface(frame: CGRect())
    }
    func updateNSView(_ view: DarlingTrackingSurface, context: NSViewRepresentableContext<Self>) {
        view.setCursor(style?.cursor)
        origin?.view = view
        if let move {
            let named = context.environment.hoverOrigins[space]
            let global = space.isGlobal
            view.trackMovement(true) { [weak view] active, point in
                guard let view else { return }
                move(active ? .active(hoverPosition(view, point, named?.view, global)) : .ended)
            }
        } else if let enter {
            view.trackMovement(false) { inside, _ in enter(inside) }
        } else {
            view.trackMovement(false, update: nil)
        }
    }
    static func dismantleNSView(_ view: DarlingTrackingSurface, coordinator: ()) {
        view.trackMovement(false, update: nil)
        view.setCursor(nil)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingTrackingSurface,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: proposal.width?.native ?? 0, height: proposal.height?.native ?? 0)
    }
}
