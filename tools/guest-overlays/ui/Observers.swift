// SPDX-License-Identifier: GPL-3.0-or-later
import GuestObservers

// Subgraph.cpp in the pinned OpenAttributeGraph leaves its observer storage
// and invalidation empty. Keep the callbacks on the CF subgraph itself.
private final class Observers {
    var valid = true
    var actions: [(id: Int, run: () -> Void)] = []
}

private func withObservers<T>(_ graph: UnsafeMutableRawPointer, _ body: (Observers) -> T) -> T {
    let existing = lockedState(graph) as? Observers
    defer { unlockState(graph) }
    let state = existing ?? Observers()
    if existing == nil { storeState(graph, state) }
    return body(state)
}

// The pinned Swift Subgraph.addObserver passes an escaping Swift closure.
@_silgen_name("OAGSubgraphAddObserver")
public func observe(_ graph: UnsafeMutableRawPointer, _ action: @escaping () -> Void) -> Int {
    withObservers(graph) { state in
        guard state.valid else { return 0 }
        let id = OAGMakeUniqueID()
        state.actions.append((id, action))
        return id
    }
}

@_cdecl("OAGSubgraphRemoveObserver")
public func remove(_ graph: UnsafeMutableRawPointer, _ id: Int) {
    withObservers(graph) { state in state.actions.removeAll { $0.id == id } }
}

@_cdecl("OAGSubgraphIsValid")
public func isValid(_ graph: UnsafeMutableRawPointer) -> Bool {
    withObservers(graph) { $0.valid }
}

@_cdecl("OAGSubgraphInvalidate")
public func invalidate(_ graph: UnsafeMutableRawPointer) {
    let actions = withObservers(graph) { state in
        state.valid = false
        let pending = state.actions
        state.actions = []
        return pending
    }
    // Callbacks can reenter invalidation, remove observers and release UI.
    for action in actions { action.run() }
}

// The pinned graph traps when OpenSwiftUI requests an asynchronous render.
// Until individual rules can mark themselves main-thread-only, run the
// complete update under the caller's synchronous main-thread handler.
// The imported CF graph method uses Swift's instance-method calling convention.
extension UnsafeRawPointer {
    @_silgen_name("$sSo11OAGGraphRefa18OpenAttributeGraphE21withMainThreadHandler_2doyyyyXEXE_yyXEtF")
    public func withMainThreadHandler(_ handler: (() -> Void) -> Void, do update: () -> Void) {
        withoutActuallyEscaping(update) { handler($0) }
    }
}
