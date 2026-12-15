// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import GuestPanels

open class HostingBase<Content: View>: NSHostingView<Content> {
    public init(base rootView: Content) {
        super.init(rootView: rootView)
    }
}
