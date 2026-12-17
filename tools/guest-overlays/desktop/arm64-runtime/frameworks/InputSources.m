// SPDX-License-Identifier: GPL-3.0-or-later
#include <CoreFoundation/CoreFoundation.h>

// Text Input Source Services Reference, TISDeselectInputSource, pp. 12-13.
// The backend currently publishes keyboard layouts only. They are switched
// with TISSelectInputSource, never deselected as palette or ink sources.
const CFStringRef kTISPropertyInputModeID = CFSTR("TISPropertyInputModeID");
extern CFTypeID TISInputSourceGetTypeID(void);
extern void *TISGetInputSourceProperty(const void *, CFStringRef);
extern const CFStringRef kTISPropertyInputSourceCategory, kTISPropertyInputSourceIsSelected;
extern const CFStringRef kTISCategoryPaletteInputSource, kTISCategoryInkInputSource;
int TISDeselectInputSource(CFTypeRef source) {
    if (!source || CFGetTypeID(source) != TISInputSourceGetTypeID())
        return -50;
    CFTypeRef category = TISGetInputSourceProperty(source, kTISPropertyInputSourceCategory);
    if (!category || !(CFEqual(category, kTISCategoryPaletteInputSource) ||
                       CFEqual(category, kTISCategoryInkInputSource)))
        return -50;
    if (TISGetInputSourceProperty(source, kTISPropertyInputSourceIsSelected) == kCFBooleanFalse)
        return 0;
    return -4; // No backend to hide an active palette or stop ink input yet.
}
