// SPDX-License-Identifier: GPL-3.0-or-later
@_cdecl("checkPredicates")
public func checkPredicates() -> Int32 {
    let a = PredicateExpressions.Value("abc")
    let b = PredicateExpressions.Value("ABC")
    let c = PredicateExpressions.Value("xyz")
    let comparison = PredicateExpressions.StringCaseInsensitiveCompare(root: a, other: b)
    guard comparison.root.value == "abc", comparison.other.value == "ABC" else { return 1 }
    let ordered = PredicateExpressions.StringLocalizedCompare(root: a, other: c)
    let contains = PredicateExpressions.StringLocalizedStandardContains(root: a, other: b)
    let excludes = PredicateExpressions.StringLocalizedStandardContains(root: a, other: c)
    let bindings = PredicateBindings()
    do {
        guard try comparison.evaluate(bindings) == .orderedSame,
              try ordered.evaluate(bindings) == .orderedAscending,
              try contains.evaluate(bindings),
              try !excludes.evaluate(bindings) else { return 2 }
    } catch { return 3 }
    return 0
}
