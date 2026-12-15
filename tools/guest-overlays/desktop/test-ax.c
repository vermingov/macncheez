// SPDX-License-Identifier: GPL-3.0-or-later
#include "AX.h"
extern int puts(const char *), printf(const char *, ...), usleep(unsigned), atoi(const char *);
#define CHECK(x)                                                                                             \
    do {                                                                                                     \
        if (!(x)) {                                                                                          \
            printf("AX failed line %d: %s\n", __LINE__, #x);                                                 \
            return 1;                                                                                        \
        }                                                                                                    \
    } while (0)
#define GET(el, name, out) AXUIElementCopyAttributeValue(el, STR(name), out)

int testAccessibility(int argc, char **argv) {
    CHECK(!AXIsProcessTrusted());
    Element system = AXUIElementCreateSystemWide();
    CHECK(system && AXUIElementGetTypeID() && CFGetTypeID(system) == AXUIElementGetTypeID());
    Ref value = system;
    CHECK(GET(system, "AXChildren", &value) == Disabled && !value);
    double rect[] = {-4.25, 2, 13, 42}, copy[4];
    Ref v = AXValueCreate(3, rect);
    CHECK(v && AXValueGetTypeID() == CFGetTypeID(v) && AXValueGetType(v) == 3);
    CHECK(!AXValueGetValue(v, 1, copy) && AXValueGetValue(v, 3, copy));
    for (int i = 0; i < 4; i++)
        CHECK(rect[i] == copy[i]);
    CFRelease(v);
    CHECK(!AXValueCreate(0, rect));
    if (argc == 1) {
        CFRelease(system);
        puts("AX types, CGRect roundtrip and disconnected denial passed");
        return 0;
    }
    int pid = atoi(argv[1]);
    Ref prompt = kAXTrustedCheckOptionPrompt, enable = kCFBooleanTrue;
    CHECK(prompt && pid > 0);
    Ref options = CFDictionaryCreate(NULL, &prompt, &enable, 1, &kCFTypeDictionaryKeyCallBacks,
                                     &kCFTypeDictionaryValueCallBacks);
    CHECK(!AXIsProcessTrustedWithOptions(options));
    CFRelease(options);
    for (int i = 0; i < 100 && !AXIsProcessTrusted(); i++)
        usleep(100000);
    CHECK(AXIsProcessTrusted());
    Element app = AXUIElementCreateApplication(pid), other = AXUIElementCreateApplication(pid + 1);
    for (int i = 0; i < 30; i++) {
        usleep(50000);
        if (!GET(system, "AXFocusedApplication", &value))
            break;
    }
    CHECK(value && CFEqual(value, app));
    CFRelease(value);
    CHECK(GET(other, "AXRole", &value) == InvalidElement && !value);
    CFRelease(other);
    CHECK(!GET(app, "AXRole", &value) && CFEqual(value, STR("AXApplication")));
    CFRelease(value);
    long count = 0;
    CHECK(!AXUIElementGetAttributeValueCount(app, STR("AXWindows"), &count) && count == 1);
    Ref windows, children;
    CHECK(!AXUIElementCopyAttributeValues(app, STR("AXWindows"), 0, 10, &windows));
    CHECK(CFArrayGetCount(windows) == 1);
    Element window = CFArrayGetValueAtIndex(windows, 0);
    CHECK(!GET(window, "AXParent", &value) && CFEqual(value, app));
    CFRelease(value);
    CHECK(!GET(window, "AXChildren", &children) && CFArrayGetCount(children) == 1);
    Element button = CFArrayGetValueAtIndex(children, 0);
    CHECK(!GET(system, "AXFocusedUIElement", &value) && CFEqual(value, button));
    CFRelease(value);
    double position[2], size[2];
    CHECK(!GET(button, "AXPosition", &value) && AXValueGetValue(value, 1, position));
    CFRelease(value);
    CHECK(!GET(button, "AXSize", &value) && AXValueGetValue(value, 2, size));
    CFRelease(value);
    CHECK(size[0] > 0 && size[1] > 0);
    Element hit = NULL;
    CHECK(!AXUIElementCopyElementAtPosition(system, position[0] + size[0] / 2, position[1] + size[1] / 2,
                                            &hit));
    CHECK(hit && CFEqual(button, hit));
    CFRelease(hit);
    CHECK(AXUIElementCopyElementAtPosition(app, -500, -500, &hit) == NoValue && !hit);
    int got = 0;
    CHECK(!AXUIElementGetPid(button, &got) && got == pid);
    CHECK(!AXUIElementCopyAttributeNames(button, &value) && CFArrayGetCount(value) >= 4);
    CFRelease(value);
    Ref attrs[] = {STR("AXTitle"), STR("AXRole"), STR("AXEnabled"), STR("AXNoSuchAttribute")};
    Ref keys = CFArrayCreate(NULL, attrs, 4, &kCFTypeArrayCallBacks);
    CHECK(!AXUIElementCopyMultipleAttributeValues(button, keys, 0, &value));
    CHECK(CFArrayGetCount(value) == 4 && CFEqual(CFArrayGetValueAtIndex(value, 0), STR("Activate")));
    CHECK(CFEqual(CFArrayGetValueAtIndex(value, 1), STR("AXButton")));
    CHECK(CFArrayGetValueAtIndex(value, 2) == kCFBooleanTrue);
    Error err;
    CHECK(AXValueGetValue(CFArrayGetValueAtIndex(value, 3), 5, &err) && err == AttributeUnsupported);
    CFRelease(value);
    CHECK(AXUIElementCopyMultipleAttributeValues(button, keys, 1, &value) == AttributeUnsupported && !value);
    CFRelease(keys);
    CHECK(!AXUIElementCopyActionNames(button, &value) && CFArrayGetCount(value) == 1);
    CHECK(CFEqual(CFArrayGetValueAtIndex(value, 0), STR("AXPress")));
    CFRelease(value);
    CHECK(!AXUIElementCopyActionDescription(button, STR("AXPress"), &value));
    CFRelease(value);
    CHECK(AXUIElementPerformAction(button, STR("AXDelete")) == ActionUnsupported);
    CHECK(!AXUIElementPerformAction(button, STR("AXPress")));
    for (int i = 0; i < 50; i++) {
        usleep(50000);
        CHECK(!GET(button, "AXTitle", &value));
        bool clicked = CFEqual(value, STR("Activated"));
        CFRelease(value);
        if (clicked)
            break;
        CHECK(i < 49);
    }
    CHECK(!AXUIElementPerformAction(button, STR("AXPress")));
    for (int i = 0; i < 50 && AXIsProcessTrusted(); i++)
        usleep(50000);
    CHECK(!AXIsProcessTrusted());
    CHECK(AXUIElementPerformAction(button, STR("AXPress")) == Disabled);
    CFRelease(children);
    CFRelease(windows);
    CFRelease(app);
    CFRelease(system);
    puts("Scoped AX reads, errors, GTK button activation and revocation passed");
    return 0;
}
