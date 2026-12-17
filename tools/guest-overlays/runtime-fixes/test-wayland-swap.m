#ifdef __linux__
#include <SDL.h>
#include <GL/gl.h>
#else
#import <AppKit/AppKit.h>
#import <OpenGL/gl.h>
#endif
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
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
int main(int argc, char **argv) {
    enum { width = 1920, height = 1080, continuousFrames = 1200 };
    int continuous = argc == 2 && !strcmp(argv[1], "--continuous");
    if (argc != 1 && !continuous) {
        fprintf(stderr, "Usage: %s [--continuous]\n", argv[0]);
        return 4;
    }
    const int frames = continuous ? continuousFrames : 300;
#ifdef __linux__
    {
        if (SDL_Init(SDL_INIT_VIDEO) != 0) return 1;
        atexit(SDL_Quit);
        SDL_Window *window = SDL_CreateWindow("Swap test", SDL_WINDOWPOS_UNDEFINED,
                SDL_WINDOWPOS_UNDEFINED, width, height, SDL_WINDOW_OPENGL | SDL_WINDOW_BORDERLESS);
        if (!window || !SDL_GL_CreateContext(window) || SDL_GL_SetSwapInterval(0)) {
            fprintf(stderr, "%s\n", SDL_GetError());
            return 1;
        }
        SDL_Delay(400);
        SDL_PumpEvents();
#else
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,width,height)
                                                      styleMask:NSWindowStyleMaskBorderless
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
#endif
        GLint viewport[4];
        glGetIntegerv(GL_VIEWPORT, viewport);
        printf("GL %s initial viewport %d %d\n", glGetString(GL_RENDERER), viewport[2], viewport[3]);
        if (viewport[2] != width || viewport[3] != height) return 3;
        printf("WORK frames=%d work_ms=%d\n", frames, continuous ? 0 : 2);
        glViewport(0,0,width,height);
        glEnable(GL_BLEND);
        glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
        double swaps[continuousFrames], start = 0;
        for (int i = -10; i < frames; ++i) {
            if (i == 0) {glFinish(); start = ms();}
            glClearColor(0,0,0,1);
            glClear(GL_COLOR_BUFFER_BIT);
            glColor4f(i & 1, 0, !(i & 1), .5f);
            for (int j = 0; j < 20; ++j)
                glRectf(-1,-1,1,1);
            if (i < 0) {
                unsigned char pixel[4];
                glReadPixels(width-1,height-1,1,1,GL_RGBA,GL_UNSIGNED_BYTE,pixel);
                if (pixel[i & 1 ? 0 : 2] < 240) return 2;
            }
            double before = ms();
#ifdef __linux__
            SDL_GL_SwapWindow(window);
#else
            [gl flushBuffer];
#endif
            if (i >= 0) swaps[i] = ms() - before;
            if (!continuous) {
                double deadline = ms() + 2.0;
                while (ms() < deadline) {} // simulate independent work between frame submissions
            }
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
