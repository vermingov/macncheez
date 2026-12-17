// SPDX-License-Identifier: GPL-3.0-or-later
@_marker public protocol DiscreteSymbolEffect {}
@_marker public protocol IndefiniteSymbolEffect {}

public struct PulseSymbolEffect: SymbolEffect, DiscreteSymbolEffect, IndefiniteSymbolEffect {
    public init() {}
}
extension BounceSymbolEffect: DiscreteSymbolEffect {
    public var up: BounceSymbolEffect { BounceSymbolEffect(variant: 0) }
    public var byLayer: BounceSymbolEffect { self }
    public var movesDown: Bool { variant == 1 }
}
extension SymbolEffectOptions {
    public struct RepeatBehavior {
        public let count: Int?
        public let delay: Double
        public static func periodic(_ count: Int? = nil, delay: Double? = nil) -> RepeatBehavior {
            RepeatBehavior(count: count, delay: max(0, delay ?? 0))
        }
    }
    public static var repeating: SymbolEffectOptions { .repeat(.periodic()) }
    public static func `repeat`(_ behavior: RepeatBehavior) -> SymbolEffectOptions {
        var option = SymbolEffectOptions(variant: 2)
        option.schedule = behavior
        return option
    }
}
