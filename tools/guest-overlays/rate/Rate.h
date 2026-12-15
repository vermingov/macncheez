// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
typedef struct CAFrameRateRange {
    float minimum, maximum, preferred;
} CAFrameRateRange;
extern const CAFrameRateRange CAFrameRateRangeDefault;
extern CAFrameRateRange CAFrameRateRangeMake(float, float, float);
extern _Bool CAFrameRateRangeIsEqualToRange(CAFrameRateRange, CAFrameRateRange);
