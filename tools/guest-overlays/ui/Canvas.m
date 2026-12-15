// SPDX-License-Identifier: GPL-3.0-or-later
#import "Drawing.h"
extern void *CGColorSpaceCreateDeviceRGB(void);
extern void CGColorSpaceRelease(void *);
extern void *CGBitmapContextCreate(void *, unsigned long, unsigned long, unsigned long,
                                   unsigned long, void *, unsigned int);
extern CGImageRef CGBitmapContextCreateImage(void *) __attribute__((cf_returns_retained));
extern void *CGBitmapContextGetData(void *);
extern void CGContextRelease(void *);
extern void CGContextSaveGState(void *);
extern void CGContextRestoreGState(void *);
extern void CGContextSetAlpha(void *, double);
extern void CGContextSetShouldAntialias(void *, _Bool);
extern void CGContextSetRGBFillColor(void *, double, double, double, double);
extern void CGContextTranslateCTM(void *, double, double);
extern void CGContextScaleCTM(void *, double, double);
extern void CGContextConcatCTM(void *, CGAffineTransform);
extern CGAffineTransform CGContextGetCTM(void *);
extern CGRect CGContextGetClipBoundingBox(void *);
extern void CGContextBeginPath(void *);
extern void CGContextAddPath(void *, CGPathRef);
extern void CGContextAddRect(void *, CGRect);
extern void CGContextFillPath(void *);
extern void CGContextEOFillPath(void *);
extern void CGContextClip(void *);
extern void CGContextEOClip(void *);
extern CGPathRef CGPathCreateCopyByTransformingPath(CGPathRef, const CGAffineTransform *)
    __attribute__((cf_returns_retained));
extern void CGPathRelease(CGPathRef);
extern void CGContextDrawImage(void *, CGRect, CGImageRef);
extern void *CGGradientCreateWithColorComponents(void *, const double *, const double *, unsigned long);
extern void CGGradientRelease(void *);
extern void CGContextDrawLinearGradient(void *, void *, CGPoint, CGPoint, unsigned int);
extern void CGContextDrawRadialGradient(void *, void *, CGPoint, double, CGPoint, double, unsigned int);

void canvasSave(void *ctx) { CGContextSaveGState(ctx); }
void canvasRestore(void *ctx) { CGContextRestoreGState(ctx); }

// Clip paths retain the transform in effect at the time of the clip call.
// Applying that transform to the path leaves the port ready for the next one.
void canvasClip(void *ctx, CGPathRef path, CGAffineTransform transform, _Bool evenOdd,
                _Bool inverse, _Bool antialias) {
    CGPathRef transformed = CGPathCreateCopyByTransformingPath(path, &transform);
    CGContextSetShouldAntialias(ctx, antialias);
    CGContextBeginPath(ctx);
    if (inverse) CGContextAddRect(ctx, CGContextGetClipBoundingBox(ctx));
    if (transformed) {
        CGContextAddPath(ctx, transformed);
        CGPathRelease(transformed);
    }
    if (evenOdd || inverse) CGContextEOClip(ctx);
    else CGContextClip(ctx);
}

void canvasFill(void *ctx, CGPathRef path, _Bool evenOdd, _Bool antialias, const double *rgba) {
    CGContextSetShouldAntialias(ctx, antialias);
    CGContextSetRGBFillColor(ctx, rgba[0], rgba[1], rgba[2], rgba[3]);
    CGContextBeginPath(ctx);
    CGContextAddPath(ctx, path);
    if (evenOdd) CGContextEOFillPath(ctx);
    else CGContextFillPath(ctx);
}

void canvasGradient(void *ctx, CGPathRef path, _Bool evenOdd, _Bool antialias,
                    const double *colors, const double *locations, unsigned long count,
                    CGPoint start, CGPoint end, double r0, double r1, _Bool radial) {
    if (!count) return;
    if (count == 1) return canvasFill(ctx, path, evenOdd, antialias, colors);
    void *space = CGColorSpaceCreateDeviceRGB();
    void *gradient = CGGradientCreateWithColorComponents(space, colors, locations, count);
    CGColorSpaceRelease(space);
    if (!gradient) return;
    CGContextSetShouldAntialias(ctx, antialias);
    CGContextBeginPath(ctx);
    CGContextAddPath(ctx, path);
    if (evenOdd) CGContextEOClip(ctx);
    else CGContextClip(ctx);
    // Extend the terminal colors to the remainder of the filled path.
    if (radial) CGContextDrawRadialGradient(ctx, gradient, start, r0, end, r1, 3);
    else CGContextDrawLinearGradient(ctx, gradient, start, end, 3);
    CGGradientRelease(gradient);
}

void canvasImage(void *ctx, CGImageRef image, CGRect rect, _Bool antialias) {
    CGContextSetShouldAntialias(ctx, antialias);
    CGContextTranslateCTM(ctx, rect.origin.x, rect.origin.y + rect.size.height);
    CGContextScaleCTM(ctx, 1, -1);
    CGContextDrawImage(ctx, (CGRect){{0,0},rect.size}, image);
}

// Apply the 4x5 matrices in straight RGBA space. Core Graphics stores
// premultiplied components, so convert on entry and premultiply on exit.
static float unit(float value) { return value > 0 ? (value < 1 ? value : 1) : 0; }
static void filterPixels(unsigned char *pixels, unsigned long length, const float *matrix) {
    for (unsigned long i = 0; i < length; ++i) {
        unsigned char *p = pixels + 4*i;
        if (!p[3]) continue;
        float rgba[] = { (float)p[0] / p[3], (float)p[1] / p[3], (float)p[2] / p[3], p[3] / 255.f };
        float result[4];
        for (int channel = 0; channel < 4; ++channel) {
            const float *row = matrix + 5 * channel;
            result[channel] = unit(row[0]*rgba[0] + row[1]*rgba[1] + row[2]*rgba[2] + row[3]*rgba[3] + row[4]);
        }
        float alpha = result[3] * 255;
        for (int j = 0; j < 3; ++j) p[j] = result[j] * alpha + 0.5f;
        p[3] = alpha + 0.5f;
    }
}

void canvasDraw(void *ctx, CGAffineTransform transform, double alpha, const float *matrices,
                unsigned long count, void (^operation)(void *) __attribute__((noescape))) {
    if (!(alpha > 0)) return;
    CGContextSetAlpha(ctx, alpha);
    if (!count) {
        CGContextConcatCTM(ctx, transform);
        operation(ctx);
        return;
    }
    CGRect bounds = CGContextGetClipBoundingBox(ctx);
    CGAffineTransform ctm = CGContextGetCTM(ctx);
    double sx = __builtin_hypot(ctm.a, ctm.b), sy = __builtin_hypot(ctm.c, ctm.d);
    double w = __builtin_ceil(bounds.size.width * sx), h = __builtin_ceil(bounds.size.height * sy);
    if (!(w >= 1 && h >= 1 && w*h <= 67108864)) return;
    void *rgb = CGColorSpaceCreateDeviceRGB();
    void *bitmap = CGBitmapContextCreate(0, w, h, 8, 4*w, rgb, 1);
    CGColorSpaceRelease(rgb);
    if (!bitmap) return;
    CGContextTranslateCTM(bitmap, 0, h);
    CGContextScaleCTM(bitmap, w / bounds.size.width, -h / bounds.size.height);
    CGContextTranslateCTM(bitmap, -bounds.origin.x, -bounds.origin.y);
    CGContextConcatCTM(bitmap, transform);
    operation(bitmap);
    for (unsigned long i = 0; i < count; ++i)
        filterPixels(CGBitmapContextGetData(bitmap), w*h, matrices + 20*i);
    CGImageRef image = CGBitmapContextCreateImage(bitmap);
    if (image) canvasImage(ctx, image, bounds, 1);
    CGContextRelease(bitmap);
}

@implementation DarlingGlassSurface
- (NSView *)hitTest:(CGPoint)point { return 0; }
@end

extern int CGContextGetType(void *);
extern unsigned long CGBitmapContextGetWidth(void *);
extern unsigned long CGBitmapContextGetHeight(void *);
extern void CGContextFlush(void *);
extern void CGContextSetRGBStrokeColor(void *, double, double, double, double);
extern void CGContextSetLineWidth(void *, double);
extern void CGContextStrokePath(void *);
extern void *malloc(unsigned long);
extern void free(void *);

// Moving sums over premultiplied components. A second pair of passes
// produces a triangular filter without allocating a kernel per pixel.
static void blurPass(const unsigned char *src, unsigned char *dst, int length, int lines,
                     int step, int stride, int radius) {
    for (int line = 0; line < lines; ++line, src += stride, dst += stride) {
        int totals[4] = {0};
        int start = 0, end = 0;
        for (int x = 0; x < length; ++x) {
            if (start < x - radius) {
                for (int c = 0; c < 4; ++c) totals[c] -= src[start * step + c];
                ++start;
            }
            while (end <= x + radius && end < length) {
                for (int c = 0; c < 4; ++c) totals[c] += src[end * step + c];
                ++end;
            }
            for (int c = 0; c < 4; ++c) dst[x * step + c] = totals[c] / (end - start);
        }
    }
}

static void blurBackdrop(void *ctx, CGRect bounds) {
    // Cocotron's bitmap accessors assume an O2BitmapContext. The type
    // value is defined by CoreGraphics/CGContextDelegatePrivate.h.
    if (CGContextGetType(ctx) != 4) return;
    CGAffineTransform t = CGContextGetCTM(ctx);
    if (!(t.a > 0 && t.d < 0 && t.b == 0 && t.c == 0)) return;
    double width = __builtin_ceil(bounds.size.width * t.a);
    double height = __builtin_ceil(bounds.size.height * -t.d);
    if (!(width > 0 && height > 0 && width * height <= 16777216)) return;
    int w = width, h = height;
    CGContextFlush(ctx);
    CGImageRef backing = CGBitmapContextCreateImage(ctx);
    if (!backing) return;
    void *rgb = CGColorSpaceCreateDeviceRGB();
    void *tile = CGBitmapContextCreate(0, w, h, 8, 4*w, rgb, 1);
    CGColorSpaceRelease(rgb);
    if (!tile) return;
    CGRect source = {{-t.tx, h - t.ty}, {CGBitmapContextGetWidth(ctx), CGBitmapContextGetHeight(ctx)}};
    CGContextDrawImage(tile, source, backing);
    CGContextFlush(tile);
    unsigned char *rgba = CGBitmapContextGetData(tile);
    unsigned char *work = malloc(4UL*w*h);
    if (rgba && work) {
        int rx = __builtin_fmin(w, __builtin_ceil(5*t.a));
        int ry = __builtin_fmin(h, __builtin_ceil(-5*t.d));
        for (int pass = 0; pass < 2; ++pass) {
            blurPass(rgba, work, w, h, 4, 4*w, rx);
            blurPass(work, rgba, h, w, 4*w, 4, ry);
        }
        CGImageRef blurred = CGBitmapContextCreateImage(tile);
        if (blurred) {
            CGContextSaveGState(ctx);
            canvasImage(ctx, blurred, bounds, 1);
            CGContextRestoreGState(ctx);
        }
    }
    free(work);
    CGContextRelease(tile);
}

void paintGlass(void *ctx, CGSize size, CGPathRef shape, _Bool dark, _Bool opaque, _Bool foreground) {
    if (!(size.width > 0 && size.height > 0)) return;
    CGContextSaveGState(ctx);
    CGContextBeginPath(ctx);
    CGContextAddPath(ctx, shape);
    CGContextClip(ctx);
    if (foreground) {
        CGContextBeginPath(ctx);
        CGContextAddPath(ctx, shape);
        CGContextSetLineWidth(ctx, 1.6);
        CGContextSetRGBStrokeColor(ctx, 1, 1, 1, dark ? 0.32 : 0.65);
        CGContextStrokePath(ctx);
    } else {
        CGRect bounds = {{0, 0}, size};
        if (!opaque) blurBackdrop(ctx, bounds);
        double level = dark ? 0.13 : 0.98;
        double colors[] = {level,level,level,opaque ? 1 : 0.35,
                           level,level,level,opaque ? 1 : 0.18};
        double stops[] = {0, 1};
        canvasGradient(ctx, shape, 0, 1, colors, stops, 2, (CGPoint){0,0},
                       (CGPoint){0,size.height}, 0, 0, 0);
    }
    CGContextRestoreGState(ctx);
}
