// SPDX-License-Identifier: GPL-3.0-or-later
// Non-primary type declaration only. The runtime supplies the type metadata.
@frozen public struct CGFloat {
    public var native: Double
    public init(_ native: Double) { self.native = native }
}
