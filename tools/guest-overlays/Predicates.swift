// SPDX-License-Identifier: GPL-3.0-or-later
// Compile as a primary file of Foundation. The non-primary model files
// provide type information and their implementations stay in the base dylib.
extension PredicateExpressions {
    public struct StringLocalizedCompare<Root: PredicateExpression, Other: PredicateExpression>:
        PredicateExpression where Root.Output: StringProtocol, Other.Output: StringProtocol {
        public let root: Root
        public let other: Other
        public init(root: Root, other: Other) {
            self.root = root
            self.other = other
        }
        public func evaluate(_ bindings: PredicateBindings) throws -> ComparisonResult {
            let lhs = try root.evaluate(bindings)
            let rhs = try other.evaluate(bindings)
            return ComparisonResult(rawValue: lhs.foundationLocalizedCompare(rhs))!
        }
    }

    public struct StringCaseInsensitiveCompare<Root: PredicateExpression, Other: PredicateExpression>:
        PredicateExpression where Root.Output: StringProtocol, Other.Output: StringProtocol {
        public let root: Root
        public let other: Other
        public init(root: Root, other: Other) {
            self.root = root
            self.other = other
        }
        public func evaluate(_ bindings: PredicateBindings) throws -> ComparisonResult {
            let lhs = try root.evaluate(bindings)
            let rhs = try other.evaluate(bindings)
            return ComparisonResult(rawValue: lhs.foundationCaseCompare(rhs))!
        }
    }

    public struct StringLocalizedStandardContains<Root: PredicateExpression, Other: PredicateExpression>:
        PredicateExpression where Root.Output: StringProtocol, Other.Output: StringProtocol {
        public let root: Root
        public let other: Other
        public init(root: Root, other: Other) {
            self.root = root
            self.other = other
        }
        public func evaluate(_ bindings: PredicateBindings) throws -> Bool {
            let text = try root.evaluate(bindings)
            let fragment = try other.evaluate(bindings)
            return text.foundationContains(fragment)
        }
    }
}
