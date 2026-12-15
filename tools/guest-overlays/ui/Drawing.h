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
typedef struct CGAffineTransform { double a, b, c, d, tx, ty; } CGAffineTransform;
void paintTextLine(void *, id, CGPoint, _Bool);
typedef void (^PaintHandler)(void *, CGSize);
@interface DarlingDrawingSurface : NSView
- (void)setPaint:(PaintHandler _Nullable)paint;
- (void)paintInPort:(void *)port;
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
#pragma clang assume_nonnull begin
void canvasClip(void *, CGPathRef, CGAffineTransform, _Bool evenOdd, _Bool inverse, _Bool antialias);
void canvasFill(void *, CGPathRef, _Bool evenOdd, _Bool antialias, const double *rgba);
void canvasGradient(void *, CGPathRef, _Bool evenOdd, _Bool antialias,
                    const double *colors, const double *locations, unsigned long count,
                    CGPoint start, CGPoint end, double r0, double r1, _Bool radial);
void canvasImage(void *, CGImageRef, CGRect, _Bool antialias);
void canvasDraw(void *, CGAffineTransform, double alpha, const float *_Nullable matrices, unsigned long count,
                void (^operation)(void *) __attribute__((noescape)));
void canvasSave(void *);
void canvasRestore(void *);
#pragma clang assume_nonnull end

@interface DarlingBrightnessSurface : DarlingDrawingSurface
@property(nonatomic) double amount;
@end
CGImageRef _Nullable copyDesktopSymbol(const char * _Nonnull name)
    __attribute__((cf_returns_retained));
#pragma clang assume_nonnull begin
typedef struct { unsigned long location, length; } GuestTextRange;
@interface NSTextView (Selection)
- (signed char)isSelectable;
- (signed char)isEditable;
- (void)setSelectable:(signed char)value;
- (void)setDrawsBackground:(signed char)value;
- (void)setSelectedRange:(GuestTextRange)range;
- (GuestTextRange)selectedRange;
- (void)selectAll:(id _Nullable)sender;
@end
@interface DarlingSelectableText : NSTextView
- (void)displayText:(NSAttributedString *)string;
@end
#pragma clang assume_nonnull end
#pragma clang assume_nonnull begin
@interface NSVisualEffectView : NSView
@property long material;
@property long state;
@property long blendingMode;
@end
@interface DarlingMaterialView : NSVisualEffectView
- (void)configureBar:(_Bool)bar active:(_Bool)active dark:(_Bool)dark;
@end
#pragma clang assume_nonnull end
extern double CTFontGetSize(id _Nonnull font);
@interface DarlingGlassSurface : DarlingDrawingSurface
@end
void paintGlass(void *_Nonnull context, CGSize size, CGPathRef _Nonnull shape,
                _Bool dark, _Bool opaque, _Bool foreground);
#pragma clang assume_nonnull begin
void paintLayer(void *port, NSView *view, CGSize points, id function,
                const float *_Nullable arguments, unsigned long count);
#pragma clang assume_nonnull end
