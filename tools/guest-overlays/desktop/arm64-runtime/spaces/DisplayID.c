// SPDX-License-Identifier: GPL-3.0-or-later
#include "Spaces.h"

// ColorSync owns both conversion directions. Use a guest-specific UUIDv8
// namespace and the backend's display ID in network byte order. Identity is
// stable for the lifetime of that output ID, not a physical monitor serial.
CFUUIDRef CGDisplayCreateUUIDFromDisplayID(uint32_t display) {
    if (!display) return NULL;
    return CFUUIDCreateWithBytes(NULL, 0x14, 0x41, 0x56, 0x8b, 0x48, 0x32, 0x82, 0x14,
                                 0xa2, 0xd0, 0x65, 0x3e, display >> 24, display >> 16,
                                 display >> 8, display);
}

uint32_t CGDisplayGetDisplayIDFromUUID(CFUUIDRef uuid) {
    if (!uuid || CFGetTypeID(uuid) != CFUUIDGetTypeID()) return 0;
    CFUUIDBytes b = CFUUIDGetUUIDBytes(uuid);
    uint32_t display = ((uint32_t)b.byte12 << 24) | ((uint32_t)b.byte13 << 16) |
                       ((uint32_t)b.byte14 << 8) | b.byte15;
    CFUUIDRef expected = CGDisplayCreateUUIDFromDisplayID(display);
    if (!expected) return 0;
    Boolean valid = CFEqual(uuid, expected);
    CFRelease(expected);
    return valid ? display : 0;
}
