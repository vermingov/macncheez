// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
typedef struct CGPoint { double x, y; } CGPoint;
typedef struct CGSize { double width, height; } CGSize;
typedef struct CGRect { CGPoint origin; CGSize size; } CGRect;
typedef const struct __CFDictionary *CFDictionaryRef;
typedef const struct CGPath *CGPathRef;
extern _Bool CGRectMakeWithDictionaryRepresentation(CFDictionaryRef _Nonnull, CGRect * _Nonnull);
extern CGPathRef _Nullable CGPathCreateCopyByFlattening(CGPathRef _Nonnull, double)
    __attribute__((cf_returns_retained));
extern _Bool hasRectKeys(CFDictionaryRef _Nonnull);
extern int countLines(CGPathRef _Nonnull);
