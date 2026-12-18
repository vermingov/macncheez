// SPDX-License-Identifier: GPL-3.0-or-later
#import <OpenGL/OpenGL.h>
#import <OpenGL/gl.h>
#include <stdio.h>
int main(void) {
    CGLPixelFormatAttribute attributes[] = {(CGLPixelFormatAttribute)0};
    CGLPixelFormatObj fmt = NULL;
    CGLContextObj ctx = NULL;
    GLint n = 0;
    CGLError err = CGLChoosePixelFormat(attributes, &fmt, &n);
    fprintf(stderr, "choose %d n %d\n", err, n);
    if (err || !fmt)
        return 1;
    err = CGLCreateContext(fmt, NULL, &ctx);
    fprintf(stderr, "create %d\n", err);
    if (err || !ctx)
        return 2;
    err = CGLSetCurrentContext(ctx);
    fprintf(stderr, "make current %d\n", err);
    if (err || !glGetString(GL_VERSION))
        return 3;
    CGLSetCurrentContext(NULL);
    CGLReleaseContext(ctx);
    CGLReleasePixelFormat(fmt);
    fprintf(stderr, "PASS create guest CGL context and query version\n");
    return 0;
}
