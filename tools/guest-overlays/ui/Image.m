// SPDX-License-Identifier: GPL-3.0-or-later
#import "Drawing.h"
extern void *CGColorSpaceCreateDeviceRGB(void);
extern void CGColorSpaceRelease(void *);
extern void *CGBitmapContextCreate(void *, unsigned long, unsigned long, unsigned long,
                                   unsigned long, void *, unsigned int);
extern CGImageRef CGBitmapContextCreateImage(void *) __attribute__((cf_returns_retained));
extern void CGContextRelease(void *);
extern void CGContextSaveGState(void *);
extern void CGContextRestoreGState(void *);
extern void CGContextScaleCTM(void *, double, double);
extern void CGContextTranslateCTM(void *, double, double);
extern void CGContextClipToRect(void *, CGRect);
extern void CGContextFillRect(void *, CGRect);
extern void CGContextSetFillColorWithColor(void *, const void *);
extern void CGContextSetAlpha(void *, double);
extern void CGContextBeginTransparencyLayer(void *, const void *);
extern void CGContextEndTransparencyLayer(void *);
extern void CGContextDrawImage(void *, CGRect, CGImageRef);
extern unsigned long CGImageGetTypeID(void);
extern unsigned long CFGetTypeID(const void *);
extern int pthread_main_np(void);

@interface CALayer : NSObject
- (CGRect)bounds;
- (CGRect)frame;
- (signed char)isHidden;
- (signed char)masksToBounds;
- (signed char)isGeometryFlipped;
- (float)opacity;
- (const void *)backgroundColor;
- (id)contents;
- (id)delegate;
- (void)layoutIfNeeded;
- (void)displayIfNeeded;
- (NSArray *)sublayers;
@end
@interface NSView (Layer)
- (CALayer *)layer;
@end
@interface NSWindow (Snapshot)
- (void)setReleasedWhenClosed:(signed char)value;
@end

// cacheDisplayInRect: in Cocotron skips layer-backed colors and images.
// Composite the model layers into a separate bitmap, never a screen capture.
static void drawLayer(CALayer *layer, void *ctx) {
    if (!layer || [layer isHidden] || [layer opacity] <= 0) return;
    [layer layoutIfNeeded];
    [layer displayIfNeeded];
    CGRect rect = [layer bounds];
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, -rect.origin.x, -rect.origin.y);
    if ([layer masksToBounds]) CGContextClipToRect(ctx, rect);
    _Bool group = [layer opacity] < 1;
    if (group) {
        CGContextSetAlpha(ctx, [layer opacity]);
        CGContextBeginTransparencyLayer(ctx, 0);
    }
    if ([layer backgroundColor]) {
        CGContextSetFillColorWithColor(ctx, [layer backgroundColor]);
        CGContextFillRect(ctx, rect);
    }
    id contents = [layer contents];
    id delegate = [layer delegate];
    if ([delegate isKindOfClass:[DarlingDrawingSurface class]]) {
        // AppKit draws these flipped surfaces into the window backing store.
        // Replay the drawing handler at the requested image scale.
        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx, rect);
        CGContextTranslateCTM(ctx, rect.origin.x, rect.origin.y + rect.size.height);
        CGContextScaleCTM(ctx, 1, -1);
        [delegate paintInPort:ctx];
        CGContextRestoreGState(ctx);
    } else if (contents && CFGetTypeID((__bridge const void *)contents) == CGImageGetTypeID())
        CGContextDrawImage(ctx, rect, (__bridge CGImageRef)contents);
    NSArray *children = [layer sublayers];
    for (unsigned long i = 0; i < [children count]; ++i) {
        CALayer *child = (CALayer *)[children objectAtIndex:i];
        CGRect frame = [child frame];
        double y = frame.origin.y;
        if ([layer isGeometryFlipped])
            y = 2 * rect.origin.y + rect.size.height - frame.origin.y - frame.size.height;
        CGContextSaveGState(ctx);
        CGContextTranslateCTM(ctx, frame.origin.x, y);
        drawLayer(child, ctx);
        CGContextRestoreGState(ctx);
    }
    if (group) CGContextEndTransparencyLayer(ctx);
    CGContextRestoreGState(ctx);
}

CGImageRef copyViewImage(NSView *view, CGSize size, double scale) {
    if (!pthread_main_np() || !(scale > 0) || !(size.width > 0 && size.height > 0)) return 0;
    double w = __builtin_ceil(size.width * scale), h = __builtin_ceil(size.height * scale);
    if (!(w > 0 && h > 0 && w * h <= 67108864 && size.width <= 65536 && size.height <= 65536))
        return 0;
    void *rgb = CGColorSpaceCreateDeviceRGB();
    void *ctx = CGBitmapContextCreate(0, w, h, 8, 0, rgb, 1);
    CGColorSpaceRelease(rgb);
    if (!ctx) return 0;
    view.frame = (CGRect){{0,0}, size};
    NSWindow *window = attachPanel(view);
    [window setReleasedWhenClosed:0];
    [view layout];
    CGContextScaleCTM(ctx, scale, scale);
    CALayer *root = [view layer];
    drawLayer(root, ctx);
    CGImageRef image = root ? CGBitmapContextCreateImage(ctx) : 0;
    [view removeFromSuperview];
    [window close];
    CGContextRelease(ctx);
    return image;
}
