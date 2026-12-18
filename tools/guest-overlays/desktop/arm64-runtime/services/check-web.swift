// SPDX-License-Identifier: GPL-3.0-or-later
import GuestGeometry
import WebKit
import GuestWeb

@main struct CheckWeb {
    @MainActor static func main() {
        let config = WKPDFConfiguration()
        config.rect = CGRect(origin: CGPoint(x: 3, y: 7), size: CGSize(width: 80, height: 50))
        precondition(config.rect?.size.width == 80 && config.rect?.origin.y == 7)
        config.rect = nil
        precondition(config.rect == nil)
        print("PASS WebKit PDF capture region round trip")
    }
}
