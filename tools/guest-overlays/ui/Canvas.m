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
