// SPDX-License-Identifier: GPL-3.0-or-later
#include <CoreAudio/CoreAudio.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// The guest native library exports the C entry points from pulse/{proplist,
// mainloop,context}.h. No Linux development headers belong in a Mach-O build.
typedef struct pa_proplist pa_proplist;
typedef struct pa_mainloop pa_mainloop;
typedef struct pa_mainloop_api pa_mainloop_api;
typedef struct pa_context pa_context;
extern pa_proplist *pa_proplist_new(void);
extern void pa_proplist_free(pa_proplist *);
extern int pa_proplist_sets(pa_proplist *, const char *, const char *);
extern const char *pa_proplist_gets(const pa_proplist *, const char *);
extern pa_mainloop *pa_mainloop_new(void);
extern void pa_mainloop_free(pa_mainloop *);
extern pa_mainloop_api *pa_mainloop_get_api(pa_mainloop *);
extern pa_context *pa_context_new_with_proplist(pa_mainloop_api *, const char *, const pa_proplist *);
extern int pa_context_get_state(const pa_context *);
extern void pa_context_unref(pa_context *);

int main(void) {
    pa_proplist *props = pa_proplist_new();
    if (!props || pa_proplist_sets(props, "application.name", "Audio test")) return 1;
    const char *name = pa_proplist_gets(props, "application.name");
    if (!name || strcmp(name, "Audio test") || pa_proplist_gets(props, "missing")) return 2;
    pa_mainloop *loop = pa_mainloop_new();
    if (!loop) return 3;
    pa_mainloop_api *api = pa_mainloop_get_api(loop);
    if (!api || api != pa_mainloop_get_api(loop)) return 4;
    pa_context *ctx = pa_context_new_with_proplist(api, name, props);
    pa_proplist_free(props);
    if (!ctx || pa_context_get_state(ctx) != 0 /* PA_CONTEXT_UNCONNECTED */) return 5;
    pa_context_unref(ctx);
    pa_mainloop_free(loop);
    puts("PASS PulseAudio properties and unconnected native context");

    AudioObjectPropertyAddress addr = {
        kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal, 0
    };
    UInt32 size = 0;
    if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &addr, 0, NULL, &size) ||
        size % sizeof(AudioObjectID)) return 6;
    if (size) {
        AudioObjectID *devices = calloc(1, size);
        UInt32 capacity = size;
        if (!devices || AudioObjectGetPropertyData(kAudioObjectSystemObject, &addr, 0,
            NULL, &size, devices) || size > capacity || size % sizeof(*devices)) return 7;
        free(devices);
    }
    puts("PASS CoreAudio enumeration without a sound server");
    return 0;
}
