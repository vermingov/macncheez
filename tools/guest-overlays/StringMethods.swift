// SPDX-License-Identifier: GPL-3.0-or-later
// ABI declarations for the StringProtocol extensions already supplied by
// the pinned Foundation overlay. NSComparisonResult is an NSInteger.
extension StringProtocol {
    @_silgen_name("$sSy10FoundationE16localizedCompareySo18NSComparisonResultVqd__SyRd__lF")
    func foundationLocalizedCompare<T: StringProtocol>(_ other: T) -> Int
    @_silgen_name("$sSy10FoundationE22caseInsensitiveCompareySo18NSComparisonResultVqd__SyRd__lF")
    func foundationCaseCompare<T: StringProtocol>(_ other: T) -> Int
    @_silgen_name("$sSy10FoundationE25localizedStandardContainsySbqd__SyRd__lF")
    func foundationContains<T: StringProtocol>(_ other: T) -> Bool
}
