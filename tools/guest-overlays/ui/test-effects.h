// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
// Simulate a precompiled consumer that links the static table directly.
// Check it against the Swift runtime's resilient conformance lookup.
extern const void *const *swift_getWitnessTable(const void *, const void *, const void **);
#define CHECK_TABLE(name, symbol) \
    extern const char name##Descriptor __asm__("_$s7SwiftUI" symbol "VAA12ViewModifierAAMc"); \
    extern const char name##Metadata __asm__("_$s7SwiftUI" symbol "VN"); \
    extern const void *const name##Table[7] __asm__("_$s7SwiftUI" symbol "VAA12ViewModifierAAWP"); \
    static inline _Bool check##name##Table(void) { \
        const void *const *table = swift_getWitnessTable(&name##Descriptor, &name##Metadata, 0); \
        if (!table || table[0] != &name##Descriptor) return 0; \
        for (unsigned i = 0; i < 7; ++i) \
            if (!table[i] || table[i] != name##Table[i]) return 0; \
        return 1; \
    }
CHECK_TABLE(Transform, "16_TransformEffect")
CHECK_TABLE(Brightness, "17_BrightnessEffect")
