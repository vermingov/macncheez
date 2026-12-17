// SPDX-License-Identifier: GPL-3.0-or-later
extension StringProtocol {
    public func applyingTransform(_ transform: NSStringTransform, reverse: Bool) -> String? {
        let source = String(self)._bridgeToObjectiveC()
        guard let value = source.applyingTransform(transform, reverse: reverse ? 1 : 0) else { return nil }
        return String(value)
    }
}
