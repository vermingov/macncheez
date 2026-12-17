// SPDX-License-Identifier: GPL-3.0-or-later
// AX client for the selected GTK test window inside check-nested-ax.
#include "AX.h"

extern int printf(const char *, ...), usleep(unsigned), atoi(const char *);
extern long write(int, const void *, size_t);

#define CHECK(x)                                                                                             \
    do {                                                                                                     \
        if (!(x)) {                                                                                          \
            printf("Nested AX failed line %d: %s\n", __LINE__, #x);                                         \
            return 1;                                                                                        \
        }                                                                                                    \
    } while (0)
#define GET(el, name, out) AXUIElementCopyAttributeValue(el, STR(name), out)

int main(int argc, char **argv) {
    CHECK(argc == 5);
    int pid = atoi(argv[1]), other = atoi(argv[2]), width = atoi(argv[3]), height = atoi(argv[4]);
    CHECK(pid > 0 && other > 0 && pid != other && width > 0 && height > 0);
    Element system = AXUIElementCreateSystemWide();
    Element app = AXUIElementCreateApplication(pid), unshared = AXUIElementCreateApplication(other);
    CHECK(system && app && unshared && !AXIsProcessTrusted());
    Ref value = app;
    CHECK(GET(app, "AXWindows", &value) == Disabled && !value);

    Ref key = kAXTrustedCheckOptionPrompt, enable = kCFBooleanTrue;
    Ref options = CFDictionaryCreate(NULL, &key, &enable, 1, &kCFTypeDictionaryKeyCallBacks,
                                     &kCFTypeDictionaryValueCallBacks);
    CHECK(options && !AXIsProcessTrustedWithOptions(options));
    CFRelease(options);
    for (int i = 0; i < 100 && !AXIsProcessTrusted(); ++i)
        usleep(100000);
    CHECK(AXIsProcessTrusted());
    CHECK(GET(unshared, "AXWindows", &value) == InvalidElement && !value);
    CHECK(!GET(app, "AXRole", &value) && CFEqual(value, STR("AXApplication")));
    CFRelease(value);
    CHECK(!GET(app, "AXFrontmost", &value) && value == kCFBooleanFalse);
    CFRelease(value);

    Ref windows;
    CHECK(!GET(app, "AXWindows", &windows) && CFArrayGetCount(windows) == 1);
    Element window = CFArrayGetValueAtIndex(windows, 0);
    int owner = 0;
    CHECK(!AXUIElementGetPid(window, &owner) && owner == pid);
    CHECK(!GET(window, "AXRole", &value) && CFEqual(value, STR("AXWindow")));
    CFRelease(value);
    CHECK(!GET(window, "AXTitle", &value) && CFEqual(value, STR("Nested AX target")));
    CFRelease(value);
    double size[2];
    CHECK(!GET(window, "AXSize", &value) && AXValueGetValue(value, 2, size));
    CFRelease(value);
    CHECK(size[0] == width && size[1] == height);
    CHECK(AXUIElementPerformAction(window, STR("AXPress")) == ActionUnsupported);
    CHECK(!AXUIElementPerformAction(window, STR("AXRaise")));
    for (int i = 0; i < 50; ++i) {
        Error status = GET(system, "AXFocusedApplication", &value);
        if (status == Success)
            break;
        CHECK(status == NoValue);
        usleep(50000);
    }
    CHECK(value && CFEqual(value, app));
    CFRelease(value);
    CHECK(!GET(system, "AXFocusedUIElement", &value) && CFEqual(value, window));
    CFRelease(value);
    CHECK(!GET(app, "AXFocusedWindow", &value) && CFEqual(value, window));
    CFRelease(value);

    // Acknowledge the raise to the isolated harness before it revokes access.
    CHECK(write(1, "raised\n", 7) == 7);
    for (int i = 0; i < 100 && AXIsProcessTrusted(); ++i)
        usleep(50000);
    CHECK(!AXIsProcessTrusted());
    CHECK(GET(window, "AXTitle", &value) == Disabled && !value);
    CHECK(AXUIElementPerformAction(window, STR("AXRaise")) == Disabled);
    CFRelease(windows);
    CFRelease(unshared);
    CFRelease(app);
    CFRelease(system);
    return 0;
}
