// SPDX-License-Identifier: GPL-3.0-or-later
#import "Drawing.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
extern void *CGColorSpaceCreateDeviceRGB(void);
extern void CGColorSpaceRelease(void *);
extern void *CGBitmapContextCreate(void *, unsigned long, unsigned long, unsigned long,
                                   unsigned long, void *, unsigned int);
extern void *CGBitmapContextGetData(void *);
extern void CGContextRelease(void *);
extern void CGContextTranslateCTM(void *, double, double);
extern void CGContextScaleCTM(void *, double, double);
extern void CGContextSetRGBFillColor(void *, double, double, double, double);
@interface NSGraphicsContext : NSObject
+ (instancetype)graphicsContextWithCGContext:(void *)context flipped:(signed char)value;
+ (instancetype)currentContext;
+ (void)setCurrentContext:(NSGraphicsContext *)context;
@end
@interface NSView (PaintTest)
- (void)drawRect:(CGRect)dirty;
@end
static inline long drawPixels(NSView *view) {
    void *rgb = CGColorSpaceCreateDeviceRGB();
    void *context = CGBitmapContextCreate(0, 240, 120, 8, 960, rgb, 1);
    CGColorSpaceRelease(rgb);
    if (!context) return -1;
    NSGraphicsContext *previous = [NSGraphicsContext currentContext];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:context flipped:1]];
    CGContextSetRGBFillColor(context, 0, 0, 0, 1);
    CGContextTranslateCTM(context, 0, 120);
    CGContextScaleCTM(context, 1, -1);
    [view drawRect:[view bounds]];
    [NSGraphicsContext setCurrentContext:previous];
    unsigned char *data = CGBitmapContextGetData(context);
    long pixels = 0;
    for (long i = 0; i < 240 * 120; ++i)
        if (data[i * 4 + 3]) ++pixels;
    CGContextRelease(context);
    return pixels;
}
extern unsigned long CGImageGetWidth(CGImageRef);
extern unsigned long CGImageGetHeight(CGImageRef);
extern void CGContextDrawImage(void *, CGRect, CGImageRef);
static inline unsigned int sampleImage(CGImageRef image) {
    void *rgb = CGColorSpaceCreateDeviceRGB();
    unsigned char data[4] = {0};
    void *context = CGBitmapContextCreate(data, 1, 1, 8, 4, rgb, 1);
    CGColorSpaceRelease(rgb);
    if (!context) return 0;
    CGContextDrawImage(context, (CGRect){{0,0},{1,1}}, image);
    CGContextRelease(context);
    return ((unsigned)data[0] << 24) | (data[1] << 16) | (data[2] << 8) | data[3];
}
static inline _Bool renderPixels(NSView *view, CGImageRef image, unsigned int *pixels) {
    void *rgb = CGColorSpaceCreateDeviceRGB();
    void *ctx = CGBitmapContextCreate(0, 64, 64, 8, 256, rgb, 1);
    CGColorSpaceRelease(rgb);
    if (!ctx) return 0;
    if (image) {
        CGContextDrawImage(ctx, (CGRect){{0,0},{64,64}}, image);
    } else {
        NSGraphicsContext *previous = [NSGraphicsContext currentContext];
        [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:ctx flipped:1]];
        CGContextTranslateCTM(ctx, 0, 64);
        CGContextScaleCTM(ctx, 1, -1);
        [view drawRect:[view bounds]];
        [NSGraphicsContext setCurrentContext:previous];
    }
    const unsigned char *p = CGBitmapContextGetData(ctx);
    for (long i = 0; i < 4096; ++i, p += 4)
        pixels[i] = ((unsigned)p[0] << 24) | (p[1] << 16) | (p[2] << 8) | p[3];
    CGContextRelease(ctx);
    return 1;
}
