// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestPlaybackTest
import SwiftUI
import UIAdditions
import _Concurrency

private func view(_ id: UInt32) -> some View {
    let modifier = _TaskValueModifier(value: id, priority: .userInitiated) {
        markTask(id, false)
        do {
            try await Task.sleep(nanoseconds: 5_000_000_000)
        } catch {
            if Task.isCancelled { markTask(id, true) }
        }
    }
    precondition(modifier.value == id && modifier.priority == .userInitiated)
    return Color.blue.modifier(modifier)
}
private func settle(_ started: UInt32, _ cancelled: UInt32) {
    for _ in 0..<50 {
        playFrames(0.02)
        if tasksSeen(false) == started && tasksSeen(true) == cancelled { break }
    }
    precondition(tasksSeen(false) == started && tasksSeen(true) == cancelled)
}
@main struct CheckTasks {
    static func main() {
        initializeApp()
        let host = NSHostingView(rootView: view(0))
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 128, height: 80))
        let window = createSceneWindow(host, host.frame.size)
        showSceneWindow(window) {}
        defer { window.close() }
        host.layout()
        settle(1, 0)
        host.rootView = view(0)
        host.layout()
        playFrames(0.08)
        settle(1, 0)
        host.rootView = view(1)
        host.layout()
        settle(3, 1)
        host.removeFromSuperview()
        host.layout()
        settle(3, 3)
        print("SwiftUI value task mounted, kept equal ID, restarted on change and cancelled on removal")
    }
}
