// SPDX-License-Identifier: GPL-3.0-or-later
import QuartzCore

@_cdecl("main")
public func testRate() -> Int32 {
    let explicit = CAFrameRateRange(minimum: 24, maximum: 120, preferred: 59.94)
    let omitted = CAFrameRateRange(minimum: 15, maximum: 60)
    let fixed = CAFrameRateRange(minimum: 24, maximum: 24, preferred: 24)
    guard explicit.minimum == 24, explicit.maximum == 120, explicit.preferred == 59.94,
          omitted.minimum == 15, omitted.maximum == 60,
          omitted.preferred == CAFrameRateRangeDefault.preferred,
          CAFrameRateRangeIsEqualToRange(fixed, CAFrameRateRangeMake(24, 24, 24)),
          !CAFrameRateRangeIsEqualToRange(explicit, omitted) else { return 1 }
    print("QuartzCore explicit, unspecified and fixed frame rate ranges passed")
    return 0
}
