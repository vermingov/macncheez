// SPDX-License-Identifier: GPL-3.0-or-later
#import "Drawing.h"

typedef struct { long location, length; } Range;
extern void CFRelease(const void *);
extern const void *CTTypesetterCreateWithAttributedString(NSAttributedString *);
extern long CTTypesetterSuggestLineBreak(const void *, long, double);
extern long CTTypesetterSuggestClusterBreak(const void *, long, double);
extern const void *CTTypesetterCreateLine(const void *, Range);
extern double CTLineGetTypographicBounds(const void *, double *, double *, double *);
extern void CTLineDraw(const void *, void *);
extern void CGContextSaveGState(void *);
extern void CGContextRestoreGState(void *);
extern void CGContextScaleCTM(void *, double, double);
extern void CGContextTranslateCTM(void *, double, double);
extern void CGContextSetTextPosition(void *, double, double);
extern void CGContextSetTextMatrix(void *, CGAffineTransform);
extern CGAffineTransform CGContextGetTextMatrix(void *);
extern CGPoint CGContextGetTextPosition(void *);
extern void CGContextSetShouldSubpixelQuantizeFonts(void *, signed char);
extern void *NSCurrentGraphicsPort(void);

CGSize layoutLines(NSAttributedString *text, CGSize limit, LineHandler handler, _Bool *truncated) {
    long count = [text length], start = 0;
    CGSize result = {0, 0};
    if (truncated) *truncated = 0;
    if (!count) return result;
    const void *typesetter = CTTypesetterCreateWithAttributedString(text);
    if (!typesetter) return result;
    while (start < count && limit.width > 0) {
        long length = CTTypesetterSuggestLineBreak(typesetter, start, limit.width);
        if (length <= 0) length = CTTypesetterSuggestClusterBreak(typesetter, start, limit.width);
        if (length <= 0 || length > count - start) break;
        const void *line = CTTypesetterCreateLine(typesetter, (Range){start, length});
        if (!line) break;
        double ascent = 0, descent = 0, leading = 0;
        double width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);
        double height = ascent + descent + leading;
        if (result.height + height > limit.height) {
            CFRelease(line);
            break;
        }
        if (handler) handler((__bridge id)line, (CGPoint){0, result.height + ascent});
        result.height += height;
        if (width > result.width) result.width = width;
        CFRelease(line);
        start += length;
    }
    CFRelease(typesetter);
    if (truncated) *truncated = start < count;
    return result;
}

void paintTextLine(void *ctx, id line, CGPoint origin, _Bool precise) {
    CGAffineTransform original = CGContextGetTextMatrix(ctx);
    CGPoint position = CGContextGetTextPosition(ctx);
    CGContextSaveGState(ctx);
    if (precise) CGContextSetShouldSubpixelQuantizeFonts(ctx, 0);
    // AppKit and SwiftUI have a downward-pointing y axis here. Core Text
    // draws glyphs upward from a baseline in the local drawing space.
    CGContextTranslateCTM(ctx, origin.x, origin.y);
    CGContextScaleCTM(ctx, 1, -1);
    CGContextSetTextMatrix(ctx, (CGAffineTransform){1,0,0,1,0,0});
    CGContextSetTextPosition(ctx, 0, 0);
    CTLineDraw((__bridge const void *)line, ctx);
    CGContextRestoreGState(ctx);
    CGContextSetTextMatrix(ctx, original);
    CGContextSetTextPosition(ctx, position.x, position.y);
}

@interface NSView (Drawing)
- (void)setNeedsDisplay:(signed char)value;
@end
@implementation DarlingDrawingSurface {
    PaintHandler _paint;
}
- (signed char)isFlipped { return 1; }
- (void)setPaint:(PaintHandler)paint {
    _paint = paint;
    [self invalidateIntrinsicContentSize];
    [self setNeedsDisplay:1];
}
- (void)drawRect:(CGRect)dirty {
    [self paintInPort:NSCurrentGraphicsPort()];
}
- (void)paintInPort:(void *)context {
    if (context && _paint) _paint(context, [self bounds].size);
}
@end

extern void CGContextSetBlendMode(void *, int);
extern void CGContextSetRGBFillColor(void *, double, double, double, double);
extern void CGContextFillRect(void *, CGRect);
@implementation DarlingBrightnessSurface
- (NSView *)hitTest:(CGPoint)point { return 0; }
- (void)setAmount:(double)amount {
    _amount = amount;
    [self setNeedsDisplay:1];
}
- (void)paintInPort:(void *)context {
    if (!context || !_amount) return;
    // An additive light or subtractive dark blend implements a constant
    // shift in all three color components on an opaque backing store.
    CGContextSaveGState(context);
    CGContextSetBlendMode(context, _amount > 0 ? 27 : 26);
    double gray = _amount > 0 ? _amount : 1 + _amount;
    CGContextSetRGBFillColor(context, gray, gray, gray, 1);
    CGContextFillRect(context, [self bounds]);
    CGContextRestoreGState(context);
}
@end

@interface NSTextStorage : NSAttributedString
- (void)setAttributedString:(NSAttributedString *)string;
@end
@interface NSAttributedString (Comparison)
- (signed char)isEqualToAttributedString:(NSAttributedString *)other;
@end
@interface NSTextContainer : NSObject
- (void)setLineFragmentPadding:(double)value;
@end
@interface NSTextView (TextLayout)
- (NSTextStorage *)textStorage;
- (NSTextContainer *)textContainer;
@end

@implementation DarlingSelectableText
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        [self setEditable:0];
        [self setSelectable:1];
        [self setDrawsBackground:0];
        [self setVerticallyResizable:0];
        [self setHorizontallyResizable:0];
        [[self textContainer] setLineFragmentPadding:0];
    }
    return self;
}
- (void)displayText:(NSAttributedString *)string {
    NSTextStorage *storage = [self textStorage];
    if ([storage isEqualToAttributedString:string]) return;
    GuestTextRange range = [self selectedRange];
    unsigned long count = [string length];
    if (range.location > count) range.location = count;
    if (range.length > count - range.location) range.length = count - range.location;
    [storage setAttributedString:string];
    [self setSelectedRange:range];
}
@end

// The pinned Cocotron visual effect view fills all materials identically.
// Sheets use an opaque surface. Retain the native state and differentiate
// the active and inactive tones while respecting the SwiftUI color scheme.
@implementation DarlingMaterialView {
    _Bool _dark;
}
- (NSView *)hitTest:(CGPoint)point { return 0; }
- (void)configureBar:(_Bool)bar active:(_Bool)active dark:(_Bool)dark {
    self.material = bar ? 10 : 12;
    self.state = active ? 1 : 2;
    self.blendingMode = 1;
    _dark = dark;
    [self setNeedsDisplay:1];
}
- (void)drawRect:(CGRect)dirty {
    void *port = NSCurrentGraphicsPort();
    if (!port) return;
    double gray = _dark ? 0.16 : 0.94;
    if (self.material == 10 && self.state == 1) gray += _dark ? 0.06 : -0.06;
    CGContextSetRGBFillColor(port, gray, gray, gray, 1);
    CGContextFillRect(port, dirty);
}
@end
