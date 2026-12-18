// SPDX-License-Identifier: GPL-3.0-or-later
#include <stdio.h>
extern void *eglGetPlatformDisplay(unsigned, void *, const long *);
extern unsigned eglInitialize(void *, int *, int *);
extern unsigned eglBindAPI(unsigned);
extern unsigned eglChooseConfig(void *, const int *, void **, int, int *);
extern void *eglCreatePbufferSurface(void *, void *, const int *);
extern void *eglCreateContext(void *, void *, void *, const int *);
extern unsigned eglMakeCurrent(void *, void *, void *, void *);
extern unsigned eglQuerySurface(void *, void *, int, int *);
extern unsigned eglDestroyContext(void *, void *);
extern unsigned eglDestroySurface(void *, void *);
extern unsigned eglTerminate(void *);
extern unsigned eglGetError(void);
extern void (*eglGetProcAddress(const char *))(void);
extern void *eglGetCurrentContext(void);
extern void *eglGetCurrentDisplay(void);
extern void *eglGetCurrentSurface(unsigned);
int main(void) {
    const int config[] = {0x3033, 1, 0x3040, 8, 0x3024, 8, 0x3023, 8, 0x3022, 8, 0x3038};
    const int size[] = {0x3057, 32, 0x3056, 16, 0x3038};
    int major = 0, minor = 0, n = 0, w = 0;
    void *d = eglGetPlatformDisplay(0x31dd, NULL, NULL), *c = NULL;
    if (!d || !eglInitialize(d, &major, &minor)) {
        fprintf(stderr, "display error %x\n", eglGetError());
        return 1;
    }
    fprintf(stderr, "EGL %d.%d\n", major, minor);
    if (!eglBindAPI(0x30a2) || !eglChooseConfig(d, config, &c, 1, &n) || n != 1)
        return 2;
    void *s = eglCreatePbufferSurface(d, c, size);
    void *ctx = eglCreateContext(d, c, NULL, NULL);
    if (!s || !ctx || !eglMakeCurrent(d, s, s, ctx))
        return 3;
    if (!eglQuerySurface(d, s, 0x3057, &w) || w != 32)
        return 4;
    if (eglGetCurrentContext() != ctx || eglGetCurrentDisplay() != d || eglGetCurrentSurface(0x3059) != s)
        return 6;
    void (*color)(float, float, float, float) = (void *)eglGetProcAddress("glClearColor");
    void (*clear)(unsigned) = (void *)eglGetProcAddress("glClear");
    void (*readback)(int, int, int, int, unsigned, unsigned, void *) =
        (void *)eglGetProcAddress("glReadPixels");
    if (!color || !clear || !readback || eglGetProcAddress("malloc"))
        return 7;
    color(1, 0, 1, 1);
    clear(0x4000);
    unsigned char pixel[4] = {0};
    readback(3, 5, 1, 1, 0x1908, 0x1401, pixel);
    if (pixel[0] != 255 || pixel[1] || pixel[2] != 255)
        return 8;
    if (!eglMakeCurrent(d, NULL, NULL, NULL) || !eglDestroyContext(d, ctx) || !eglDestroySurface(d, s) ||
        !eglTerminate(d))
        return 5;
    fprintf(stderr, "PASS guest EGL pbuffer, current handles and GL pixel readback\n");
    return 0;
}
