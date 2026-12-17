// SPDX-License-Identifier: GPL-3.0-or-later
import GuestViews
import GuestGeometry
import Symbols

extension NSScreen {
    public var auxiliaryTopLeftArea: CGRect? {
        let rect = leftAccessoryRect()
        return rect.size.width > 0 && rect.size.height > 0 ? rect : nil
    }
    public var auxiliaryTopRightArea: CGRect? {
        let rect = rightAccessoryRect()
        return rect.size.width > 0 && rect.size.height > 0 ? rect : nil
    }
}
extension NSImageView {
    public func addSymbolEffect<E>(_ effect: E, options: SymbolEffectOptions = .default, animated: Bool = true)
        where E: SymbolEffect & DiscreteSymbolEffect & IndefiniteSymbolEffect {
        guard effect is PulseSymbolEffect else { return }
        MCSymbolAnimation(self, 0, options.schedule.count ?? -1, options.schedule.delay, animated)
    }
    public func addSymbolEffect<E>(_ effect: E, options: SymbolEffectOptions = .default, animated: Bool = true)
        where E: SymbolEffect & DiscreteSymbolEffect {
        guard let bounce = effect as? BounceSymbolEffect else { return }
        MCSymbolAnimation(self, bounce.movesDown ? -1 : 1, options.schedule.count ?? -1,
                          options.schedule.delay, animated)
    }
}
