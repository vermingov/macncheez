// SPDX-License-Identifier: GPL-3.0-or-later
// OpenSwiftUI and its clients can reference a ViewModifier conformance in
// two ways. The split build imports a resilient protocol, so Swift emits a
// conformance descriptor and builds the witnesses at runtime. Clients built
// with the protocol in the same module also use a direct witness table.
//
// For x86-64, preserve the conformance header and all six requirements in
// the pinned OpenSwiftUICore/Modifier/ViewModifier.swift protocol. Obtain
// the actual implementations from Swift, including the associated type
// and its conformance. Only fixed-layout, nongeneric modifiers belong here.
typedef struct {
    const void *conformance;
    const void *bodyView;
    const void *bodyType;
    const void *makeView;
    const void *makeViewList;
    const void *viewListCount;
    const void *body;
} ModifierTable;
extern const ModifierTable *swift_getWitnessTable(const void *, const void *, const void **);

#define DIRECT_MODIFIER_TABLE(name, symbol) \
    extern const char name##Descriptor __asm__("_$s7SwiftUI" symbol "VAA12ViewModifierAAMc"); \
    extern const char name##Metadata __asm__("_$s7SwiftUI" symbol "VN"); \
    ModifierTable name##Table __asm__("_$s7SwiftUI" symbol "VAA12ViewModifierAAWP"); \
    __attribute__((constructor)) static void register##name(void) { \
        name##Table = *swift_getWitnessTable(&name##Descriptor, &name##Metadata, 0); \
    }

DIRECT_MODIFIER_TABLE(Transform, "16_TransformEffect")
DIRECT_MODIFIER_TABLE(Brightness, "17_BrightnessEffect")
