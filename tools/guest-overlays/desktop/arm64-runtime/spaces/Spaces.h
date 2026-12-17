// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import <CoreFoundation/CoreFoundation.h>
#include <stdint.h>
#include <CoreGraphics/CGGeometry.h>
#include <CoreGraphics/CGError.h>

extern const CFStringRef kCGWindowBackingLocationVideoMemory;

CFUUIDRef CGDisplayCreateUUIDFromDisplayID(uint32_t display);
uint32_t CGDisplayGetDisplayIDFromUUID(CFUUIDRef uuid);

CFStringRef CGSCopyActiveMenuBarDisplayIdentifier(uint32_t connection);
CFArrayRef CGSCopyManagedDisplaySpaces(uint32_t connection);
CFStringRef CGSCopyManagedDisplayForSpace(uint32_t connection, uint64_t space);
CFArrayRef CGSCopySpacesForWindows(uint32_t connection, uint32_t mask, CFArrayRef windows);
uint64_t CGSGetActiveSpace(uint32_t connection);
int32_t CGSSpaceGetType(uint32_t connection, uint64_t space);
CFArrayRef CGSCopySpaces(uint32_t connection, uint32_t mask);

CFStringRef SLSCopyActiveMenuBarDisplayIdentifier(uint32_t connection);
CFArrayRef SLSCopyManagedDisplaySpaces(uint32_t connection);
CFStringRef SLSCopyManagedDisplayForSpace(uint32_t connection, uint64_t space);
CFArrayRef SLSCopySpacesForWindows(uint32_t connection, uint32_t mask, CFArrayRef windows);
uint64_t SLSGetActiveSpace(uint32_t connection);
int32_t SLSSpaceGetType(uint32_t connection, uint64_t space);
CFArrayRef SLSCopySpaces(uint32_t connection, uint32_t mask);
uint32_t SLSMainConnectionID(void);
CGError SLSGetWindowBounds(uint32_t connection, uint32_t window, CGRect *bounds);
CFStringRef SLSCopyBestManagedDisplayForRect(uint32_t connection, CGRect bounds);
CFStringRef SLSCopyBestManagedDisplayForPoint(uint32_t connection, CGPoint point);
CFArrayRef SLSCopyManagedDisplays(uint32_t connection);
uint64_t SLSManagedDisplayGetCurrentSpace(uint32_t connection, CFStringRef display);
CFStringRef SLSCopyManagedDisplayForWindow(uint32_t connection, uint32_t window);

int32_t CGSSetBackgroundEventMask(uint32_t connection, uint32_t mask);
void CGSGetBackgroundEventMask(uint32_t connection, uint32_t *mask);
#ifdef MC_EXPERIMENTAL_GESTURE_MASK
int32_t CGSSetGestureEventSubmask(uint32_t connection, uint32_t mask);
void CGSGetGestureEventSubmask(uint32_t connection, uint32_t *mask);
#endif
