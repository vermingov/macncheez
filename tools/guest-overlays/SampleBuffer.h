// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "modules/Media.h"
typedef CVBufferRef CVImageBufferRef;
_Static_assert(sizeof(CMTime) == 24, "unexpected CMTime layout");

#define GETTER __attribute__((swiftcall))
#define SELF __attribute__((swift_context)) CMSampleBufferRef
#define EXPORTED(name) __asm__("_$sSo17CMSampleBufferRefa9CoreMediaE" name)

GETTER long numberOfSamples(SELF sample) EXPORTED("10numSamplesSivg");
GETTER CMTime presentationTime(SELF sample)
    EXPORTED("21presentationTimeStampSo6CMTimeavg");
GETTER CMTime duration(SELF sample) EXPORTED("8durationSo6CMTimeavg");
GETTER CMBlockBufferRef dataBuffer(SELF sample)
    EXPORTED("04dataB0So07CMBlockbC0aSgvg");
GETTER CVImageBufferRef imageBuffer(SELF sample)
    EXPORTED("05imageB0So08CVBufferC0aSgvg");
GETTER CMFormatDescriptionRef formatDescription(SELF sample)
    EXPORTED("17formatDescriptionSo08CMFormatgC0aSgvg");
