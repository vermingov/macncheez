// SPDX-License-Identifier: GPL-3.0-or-later
#import "Spaces.h"
#import <CoreGraphics/CGSServerSPI.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreGraphics/CGSConnection.h>
#import <CoreGraphics/CoreGraphicsPrivate.h>

// This key is optional. Leave the field absent for windows whose backing
// location is unknown to the guest rather than inferring it from opacity.
const CFStringRef kCGWindowBackingLocationVideoMemory = CFSTR("kCGWindowBackingLocationVideoMemory");

// Legacy callers enter through CoreGraphics. Keep a single source of truth
// in SkyLight backed by Cocotron's original connection and window primitives.
CFStringRef CGSCopyActiveMenuBarDisplayIdentifier(uint32_t cid) {
    return SLSCopyActiveMenuBarDisplayIdentifier(cid);
}

CFArrayRef CGSCopyManagedDisplaySpaces(uint32_t cid) {
    return SLSCopyManagedDisplaySpaces(cid);
}

CFStringRef CGSCopyManagedDisplayForSpace(uint32_t cid, uint64_t sid) {
    return SLSCopyManagedDisplayForSpace(cid, sid);
}

CFArrayRef CGSCopySpacesForWindows(uint32_t cid, uint32_t mask, CFArrayRef windows) {
    return SLSCopySpacesForWindows(cid, mask, windows);
}

uint64_t CGSGetActiveSpace(uint32_t cid) {
    return SLSGetActiveSpace(cid);
}

int32_t CGSSpaceGetType(uint32_t cid, uint64_t sid) {
    return SLSSpaceGetType(cid, sid);
}

CFArrayRef CGSCopySpaces(uint32_t cid, uint32_t mask) {
    return SLSCopySpaces(cid, mask);
}

// QUIRK: the connection-scoped 32-bit mask is observable through the CGS
// getter. References: https://github.com/NUIKit/CGSInternal/blob/master/CGSEvent.h
// and https://pastebin.ca/648965 (independent historical declaration).
// check-spaces.m checks round trips and rejection of an unknown connection.
// This preference cannot grant input access or subscribe to Linux events.
static CFStringRef backgroundKey(void) {
    return CFSTR("org.macncheez.CoreGraphics.backgroundEventMask");
}

static int32_t setMask(uint32_t cid, CFStringRef key, uint32_t mask) {
    if (!_CGSConnectionForID(cid)) return kCGErrorInvalidConnection;
    int64_t bits = mask;
    CFNumberRef value = mask ? CFNumberCreate(NULL, kCFNumberSInt64Type, &bits) : NULL;
    if (mask && !value) return kCGErrorFailure;
    CGError status = CGSSetConnectionProperty(cid, cid, key, value);
    if (value) CFRelease(value);
    return status;
}

static void getMask(uint32_t cid, CFStringRef key, uint32_t *mask) {
    if (!mask) return;
    *mask = 0;
    CFTypeRef value = NULL;
    if (CGSCopyConnectionProperty(cid, cid, key, &value) || !value) return;
    int64_t bits;
    if (CFGetTypeID(value) == CFNumberGetTypeID() &&
        CFNumberGetValue(value, kCFNumberSInt64Type, &bits))
        *mask = (uint32_t)bits;
    CFRelease(value);
}

int32_t CGSSetBackgroundEventMask(uint32_t cid, uint32_t mask) {
    return setMask(cid, backgroundKey(), mask);
}

void CGSGetBackgroundEventMask(uint32_t cid, uint32_t *mask) {
    getMask(cid, backgroundKey(), mask);
}

// QUIRK: the public symbol inventory names both gesture accessors, without
// a verified ABI. https://github.com/NUIKit/CGSInternal/issues/3
// Maintainer-approved inference for isolated testing only. Model this pair
// after the background mask above, with independent per-connection storage.
// No macOS version verified. check-spaces.m checks separation and clearing.
#ifdef MC_EXPERIMENTAL_GESTURE_MASK
static CFStringRef gestureKey(void) {
    return CFSTR("org.macncheez.CoreGraphics.gestureEventSubmask");
}

int32_t CGSSetGestureEventSubmask(uint32_t cid, uint32_t mask) {
    return setMask(cid, gestureKey(), mask);
}

void CGSGetGestureEventSubmask(uint32_t cid, uint32_t *mask) {
    getMask(cid, gestureKey(), mask);
}
#endif
