#import <AppKit/AppKit.h>
#import <OpenGL/gl.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
static double ms(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return 1000. * t.tv_sec + t.tv_nsec / 1e6;
}
static int compare(const void *a, const void *b) {
    double x = *(const double *)a, y = *(const double *)b;
    return (x > y) - (x < y);
}
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,1280,720)
                                                      styleMask:NSWindowStyleMaskTitled
                                                        backing:NSBackingStoreBuffered defer:NO];
        [window makeKeyAndOrderFront:nil];
        NSOpenGLPixelFormatAttribute attributes[] = {NSOpenGLPFADoubleBuffer, NSOpenGLPFAColorSize, 24, 0};
        NSOpenGLPixelFormat *format = [[NSOpenGLPixelFormat alloc] initWithAttributes:attributes];
        NSOpenGLContext *gl = [[NSOpenGLContext alloc] initWithFormat:format shareContext:nil];
        if (!gl) return 1;
        [gl setView:[window contentView]];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.4]];
        [gl makeCurrentContext];
        GLint interval = 0;
        [gl setValues:&interval forParameter:NSOpenGLCPSwapInterval];
        glViewport(0,0,1280,720);
        glEnable(GL_BLEND);
        glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
        enum { frames = 120 };
        double swaps[frames], start = 0;
        for (int i = -10; i < frames; ++i) {
            if (i == 0) {glFinish(); start = ms();}
            glClearColor(0,0,0,1);
            glClear(GL_COLOR_BUFFER_BIT);
            glColor4f(i & 1, 0, !(i & 1), .5f);
            for (int j = 0; j < 20; ++j)
                glRectf(-1,-1,1,1);
            if (i < 0) {
                unsigned char pixel[4];
                glReadPixels(10,10,1,1,GL_RGBA,GL_UNSIGNED_BYTE,pixel);
                if (pixel[i & 1 ? 0 : 2] < 240) return 2;
            }
            double before = ms();
            [gl flushBuffer];
            if (i >= 0) swaps[i] = ms() - before;
            double deadline = ms() + 2.0;
            while (ms() < deadline) {} // simulate independent work between frame submissions
        }
        glFinish();
        double total = ms()-start;
        qsort(swaps,frames,sizeof(double),compare);
        GLenum error = glGetError();
        printf("TEST wall_ms=%.2f frames_per_sec=%.2f swap_p50=%.3f swap_p95=%.3f error=%d\n",
               total,1000*frames/total,swaps[frames/2],swaps[frames*95/100],error);
        return error != GL_NO_ERROR;
    }
}
