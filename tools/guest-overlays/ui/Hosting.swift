// SPDX-License-Identifier: GPL-3.0-or-later
import GuestHosting
import SwiftUI
import GuestPanels
import HostingBridge

open class ArchiveHostingView<Content: View>: HostingBase<Content> {
    public required init(rootView: Content) {
        super.init(base: rootView)
    }
    public required init?(coder: NSCoder, rootView: Content) {
        super.init(base: rootView)
        guard configureArchive(self, coder) else { return nil }
    }
}
