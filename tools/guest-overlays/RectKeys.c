// SPDX-License-Identifier: GPL-3.0-or-later
#include "modules/Geometry.h"
extern unsigned char CFDictionaryContainsKey(CFDictionaryRef, const void *);
#define KEY(name) __builtin___CFStringMakeConstantString(name)

// The pinned Cocotron point and size readers pass an absent value to
// CFGetTypeID. Check the four keys before delegating numeric conversion.
_Bool hasRectKeys(CFDictionaryRef dictionary) {
    return CFDictionaryContainsKey(dictionary, KEY("X")) &&
           CFDictionaryContainsKey(dictionary, KEY("Y")) &&
           CFDictionaryContainsKey(dictionary, KEY("Width")) &&
           CFDictionaryContainsKey(dictionary, KEY("Height"));
}
