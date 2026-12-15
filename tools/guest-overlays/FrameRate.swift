// SPDX-License-Identifier: GPL-3.0-or-later
@_exported import GuestRate

extension CAFrameRateRange {
    public init(minimum: Float, maximum: Float, preferred: Float? = nil) {
        self = CAFrameRateRangeMake(minimum, maximum, preferred ?? CAFrameRateRangeDefault.preferred)
    }
}
