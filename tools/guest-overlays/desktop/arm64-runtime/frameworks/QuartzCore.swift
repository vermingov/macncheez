// SPDX-License-Identifier: GPL-3.0-or-later
@_exported import GuestDSP
extension CATransform3D {
    public func _bridgeToObjectiveC() -> NSValue { MCTransformValue(self) }
}
