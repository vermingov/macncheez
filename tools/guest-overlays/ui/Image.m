// SPDX-License-Identifier: GPL-3.0-or-later
#import "Drawing.h"
#import "Shaders.h"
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

extern unsigned long CGBitmapContextGetWidth(void *);
extern unsigned long CGBitmapContextGetHeight(void *);
extern unsigned long CGBitmapContextGetBytesPerRow(void *);
extern void *CGBitmapContextGetData(void *);
extern CGRect CGContextGetClipBoundingBox(void *);
extern CGAffineTransform CGContextGetCTM(void *);
extern CGRect CGRectApplyAffineTransform(CGRect, CGAffineTransform);
extern void CGContextFlush(void *);

// ImageRenderer owns this premultiplied RGBA bitmap. Shift each channel
// proportionally to its coverage, preserving partially transparent edges.
static void adjustBrightness(void *ctx, CGRect bounds, double amount) {
    if (!amount || !__builtin_isfinite(amount)) return;
    CGContextSaveGState(ctx);
    CGContextClipToRect(ctx, bounds);
    CGRect rect = CGRectApplyAffineTransform(CGContextGetClipBoundingBox(ctx), CGContextGetCTM(ctx));
    CGContextRestoreGState(ctx);
    if (!(rect.size.width > 0 && rect.size.height > 0)) return;
    CGContextFlush(ctx);
    unsigned char *data = CGBitmapContextGetData(ctx);
    unsigned long width = CGBitmapContextGetWidth(ctx), height = CGBitmapContextGetHeight(ctx);
    unsigned long stride = CGBitmapContextGetBytesPerRow(ctx);
    if (!data || !width || !height || stride < width * 4) return;
    double x0 = __builtin_fmax(0, __builtin_floor(rect.origin.x));
    double y0 = __builtin_fmax(0, __builtin_floor(rect.origin.y));
    double x1 = __builtin_fmin(width, __builtin_ceil(rect.origin.x + rect.size.width));
    double y1 = __builtin_fmin(height, __builtin_ceil(rect.origin.y + rect.size.height));
    if (!(x0 < x1 && y0 < y1)) return;
    for (unsigned long y = y0; y < y1; ++y) {
        unsigned char *pixel = data + (height - y - 1) * stride + (unsigned long)x0 * 4;
        for (unsigned long x = x0; x < x1; ++x, pixel += 4) {
            double change = amount * pixel[3];
            for (int c = 0; c < 3; ++c) {
                double value = pixel[c] + change;
                pixel[c] = value <= 0 ? 0 : value >= pixel[3] ? pixel[3] : value + 0.5;
            }
        }
    }
}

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
    if ([delegate isKindOfClass:[DarlingBrightnessSurface class]]) {
        adjustBrightness(ctx, rect, [delegate amount]);
    } else if ([delegate isKindOfClass:[DarlingDrawingSurface class]]) {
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

static CGImageRef copySnapshot(NSView *view, CGSize size, double scale, id shader,
                               const float *arguments, unsigned long count)
    __attribute__((cf_returns_retained));
static CGImageRef copySnapshot(NSView *view, CGSize size, double scale, id shader,
                               const float *arguments, unsigned long count) {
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
    if (root && shader) {
        CGContextFlush(ctx);
        unsigned char *pixels = CGBitmapContextGetData(ctx);
        if (!pixels || !applyLayer(shader, arguments, count, pixels, w, h,
                                   CGBitmapContextGetBytesPerRow(ctx), scale)) root = 0;
    }
    CGImageRef image = root ? CGBitmapContextCreateImage(ctx) : 0;
    [view removeFromSuperview];
    [window close];
    CGContextRelease(ctx);
    return image;
}

CGImageRef copyViewImage(NSView *view, CGSize size, double scale) {
    return copySnapshot(view, size, scale, 0, 0, 0);
}

extern void CGImageRelease(CGImageRef);
extern void NSLog(NSString *, ...);
void paintLayer(void *port, NSView *view, CGSize points, id function,
                const float *arguments, unsigned long count) {
    if (!(points.width > 0 && points.height > 0)) return;
    CGAffineTransform matrix = CGContextGetCTM(port);
    double scale = __builtin_hypot(matrix.a, matrix.b);
    CGImageRef image = copySnapshot(view, points, scale, function, arguments, count);
    if (!image) {
        NSLog(@"Layer effect could not render its Metal texture");
        return;
    }
    CGContextSaveGState(port);
    canvasImage(port, image, (CGRect){{0,0},points}, 1);
    CGContextRestoreGState(port);
    CGImageRelease(image);
}

#include "Symbols.inc"
extern int strcmp(const char *, const char *);

CGImageRef copyDesktopSymbol(const char *name) {
    unsigned low = 0, high = sizeof(symbols) / sizeof(symbols[0]);
    while (low < high) {
        unsigned mid = low + (high - low) / 2;
        int order = strcmp(name, symbols[mid].name);
        if (order < 0) high = mid;
        else if (order > 0) low = mid + 1;
        else {
            const unsigned char *mask = masks[symbols[mid].index];
            void *rgb = CGColorSpaceCreateDeviceRGB();
            void *ctx = CGBitmapContextCreate(0, 32, 32, 8, 128, rgb, 1);
            CGColorSpaceRelease(rgb);
            if (!ctx) return 0;
            unsigned char *pixels = CGBitmapContextGetData(ctx);
            for (unsigned i = 0; i < 1024; ++i) {
                pixels[4*i] = pixels[4*i+1] = pixels[4*i+2] = 0;
                pixels[4*i+3] = mask[i];
            }
            CGImageRef result = CGBitmapContextCreateImage(ctx);
            CGContextRelease(ctx);
            return result;
        }
    }
    return 0;
}
