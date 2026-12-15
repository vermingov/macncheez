// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

private struct Record {
    let count: Int
    let label: String
}

@_cdecl("checkComparator")
public func checkComparator() -> Int32 {
    let a = Record(count: 2, label: "a")
    let b = Record(count: 1, label: "b")
    var compare = KeyPathComparator(\Record.count)
    guard compare.keyPath == \Record.count, compare.order == .forward,
          compare.compare(a, b) == .orderedDescending,
          compare.compare(a, a) == .orderedSame else { return 1 }
    compare.order = .reverse
    let reverse = KeyPathComparator(\Record.count, order: .reverse)
    guard compare == reverse, compare.hashValue == reverse.hashValue,
          compare.compare(a, b) == .orderedAscending else { return 2 }
    let label = KeyPathComparator(\Record.label)
    guard label.compare(a, b) == .orderedAscending, label != reverse else { return 3 }
    return 0
}
