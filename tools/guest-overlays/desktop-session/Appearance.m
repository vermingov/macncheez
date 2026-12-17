// SPDX-License-Identifier: GPL-3.0-or-later
// Runs inside a desktop app's private prefix. Use the same preferences and
// notification centers as AppKit so existing windows can update in place.
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <string.h>

int main(int argc, char **argv) {
    if (argc != 2 || (strcmp(argv[1], "dark") && strcmp(argv[1], "light")))
        return 2;
    @autoreleasepool {
        Boolean dark = !strcmp(argv[1], "dark");
        CFStringRef style = dark ? CFSTR("Dark") : NULL;
        CFPreferencesSetValue(CFSTR("AppleInterfaceStyle"), style,
            kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        if (!CFPreferencesSynchronize(kCFPreferencesAnyApplication,
                kCFPreferencesCurrentUser, kCFPreferencesAnyHost))
            return 1;
        CFNotificationCenterRef center = CFNotificationCenterGetDistributedCenter();
        if (center)
            CFNotificationCenterPostNotification(center,
                CFSTR("AppleInterfaceThemeChangedNotification"), NULL, NULL, true);
    }
    return 0;
}
