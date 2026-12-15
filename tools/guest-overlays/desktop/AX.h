// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef const void *Ref;
typedef unsigned long TypeID;
typedef struct AXElement const *Element;
typedef int Error;
enum {
    Success = 0,
    Failure = -25200,
    IllegalArgument = -25201,
    InvalidElement = -25202,
    CannotComplete = -25204,
    AttributeUnsupported = -25205,
    ActionUnsupported = -25206,
    NotImplemented = -25208,
    Disabled = -25211,
    NoValue = -25212,
    ParameterUnsupported = -25213
};
extern Ref const kCFBooleanTrue, kCFBooleanFalse, kAXTrustedCheckOptionPrompt;
extern const char kCFTypeDictionaryKeyCallBacks, kCFTypeDictionaryValueCallBacks, kCFTypeArrayCallBacks;
extern Ref CFDictionaryCreate(Ref, Ref *, Ref *, long, Ref, Ref);
extern Ref CFDictionaryGetValue(Ref, Ref);
extern TypeID CFGetTypeID(Ref), CFArrayGetTypeID(void), CFStringGetTypeID(void), CFDictionaryGetTypeID(void);
extern unsigned char CFEqual(Ref, Ref);
extern void CFRelease(Ref);
extern Ref CFRetain(Ref);
extern long CFArrayGetCount(Ref);
extern Ref CFArrayGetValueAtIndex(Ref, long);
extern Ref CFArrayCreate(Ref, Ref *, long, Ref);
#define STR(s) __builtin___CFStringMakeConstantString(s)
extern bool AXIsProcessTrusted(void), AXIsProcessTrustedWithOptions(Ref);
extern TypeID AXUIElementGetTypeID(void), AXValueGetTypeID(void);
extern Element AXUIElementCreateSystemWide(void), AXUIElementCreateApplication(int);
extern Error AXUIElementGetPid(Element, int *);
extern Error AXUIElementCopyAttributeValue(Element, Ref, Ref *);
extern Error AXUIElementCopyAttributeValues(Element, Ref, long, long, Ref *);
extern Error AXUIElementGetAttributeValueCount(Element, Ref, long *);
extern Error AXUIElementCopyAttributeNames(Element, Ref *);
extern Error AXUIElementCopyActionNames(Element, Ref *);
extern Error AXUIElementCopyActionDescription(Element, Ref, Ref *);
extern Error AXUIElementPerformAction(Element, Ref);
extern Error AXUIElementCopyMultipleAttributeValues(Element, Ref, unsigned, Ref *);
extern Ref AXValueCreate(unsigned, Ref);
extern unsigned AXValueGetType(Ref);
extern bool AXValueGetValue(Ref, unsigned, void *);
extern Error AXUIElementCopyElementAtPosition(Element, float, float, Element *);
