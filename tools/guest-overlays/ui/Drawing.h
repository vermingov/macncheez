// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "Panels.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
#pragma clang assume_nonnull begin
@interface NSAttributedString : NSObject
- (NSString *)string;
- (instancetype)initWithString:(NSString *)string;
- (long)length;
@end
typedef void (^LineHandler)(id line, CGPoint origin);
CGSize layoutLines(NSAttributedString *, CGSize, LineHandler _Nullable, _Bool *_Nullable);
typedef struct { double a, b, c, d, tx, ty; } CGAffineTransform;
void paintTextLine(void *, id, CGPoint, _Bool, CGAffineTransform, double);
typedef void (^PaintHandler)(void *, CGSize);
@interface DarlingDrawingSurface : NSView
- (void)setPaint:(PaintHandler _Nullable)paint;
@end
#pragma clang assume_nonnull end
extern CGAffineTransform CGAffineTransformConcat(CGAffineTransform, CGAffineTransform);
#pragma clang assume_nonnull begin
typedef struct __attribute__((objc_bridge(id))) CGImage *CGImageRef;
@interface NSImage : NSObject
- (instancetype)initWithCGImage:(CGImageRef)image size:(CGSize)size;
- (CGSize)size;
@end
CGImageRef _Nullable copyViewImage(NSView *view, CGSize points, double scale)
    __attribute__((cf_returns_retained));
#pragma clang assume_nonnull end
