// SPDX-License-Identifier: GPL-3.0-or-later
@frozen public enum SortOrder: Hashable, Sendable {
    case forward, reverse
}

@frozen public enum ComparisonResult: Int, Sendable {
    case orderedAscending = -1
    case orderedSame = 0
    case orderedDescending = 1
}

public protocol SortComparator<Compared>: Hashable {
    associatedtype Compared
    var order: SortOrder { get set }
    func compare(_ lhs: Compared, _ rhs: Compared) -> ComparisonResult
}

public struct KeyPathComparator<Compared>: SortComparator {
    public let keyPath: PartialKeyPath<Compared>
    public var order: SortOrder
    private let forward: (Compared, Compared) -> ComparisonResult

    public init<Value: Comparable>(_ path: KeyPath<Compared, Value>,
                                   order: SortOrder = .forward) {
        self.keyPath = path
        self.order = order
        self.forward = { lhs, rhs in
            let a = lhs[keyPath: path]
            let b = rhs[keyPath: path]
            if a < b { return .orderedAscending }
            if b < a { return .orderedDescending }
            return .orderedSame
        }
    }

    public func compare(_ lhs: Compared, _ rhs: Compared) -> ComparisonResult {
        order == .forward ? forward(lhs, rhs) : forward(rhs, lhs)
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.keyPath == rhs.keyPath && lhs.order == rhs.order
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(keyPath)
        hasher.combine(order)
    }
}
