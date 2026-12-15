// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import SwiftUI
import _Concurrency

// Retain the pinned modifier's value layout. Tie its task to the native
// window because the base appearance action does not fire in the guest.
@frozen public struct _TaskValueModifier<Value: Equatable>: ViewModifier {
    public var action: @Sendable () async -> Void
    public var priority: TaskPriority
    public var value: Value

    public init(value: Value, priority: TaskPriority, action: @escaping @Sendable () async -> Void) {
        self.action = action
        self.priority = priority
        self.value = value
    }
    public func body(content: _ViewModifier_Content<Self>) -> some View {
        content.overlay(TaskAnchor(source: self), alignment: .center)
    }
}

private struct TaskAnchor<Value: Equatable>: NSViewRepresentable {
    let source: _TaskValueModifier<Value>
    final class Coordinator {
        var running: (value: Value, task: Task<Void, Never>)?
        func stop() {
            running?.task.cancel()
            running = nil
        }
        func update(_ next: _TaskValueModifier<Value>) {
            if let running, running.value == next.value { return }
            stop()
            running = (next.value, Task.detached(priority: next.priority, operation: next.action))
        }
        deinit { stop() }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingPresentationAnchor {
        DarlingPresentationAnchor(frame: CGRect())
    }
    func updateNSView(_ view: DarlingPresentationAnchor, context: NSViewRepresentableContext<Self>) {
        view.configure { [weak coordinator = context.coordinator] window, _ in
            if window == nil { coordinator?.stop() }
            else { coordinator?.update(source) }
        }
    }
    static func dismantleNSView(_ view: DarlingPresentationAnchor, coordinator: Coordinator) {
        view.configure(nil)
        coordinator.stop()
    }
}
