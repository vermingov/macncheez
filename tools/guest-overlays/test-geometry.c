// SPDX-License-Identifier: GPL-3.0-or-later
#include "modules/Geometry.h"
extern CFDictionaryRef CGRectCreateDictionaryRepresentation(CGRect);
extern CFDictionaryRef CFDictionaryCreate(const void *, const void *, const void *, long, const void *, const void *);
extern void CFRelease(const void *);
extern void *CGPathCreateMutable(void);
extern void CGPathMoveToPoint(void *, const void *, double, double);
extern void CGPathAddCurveToPoint(void *, const void *, double, double, double, double, double, double);
typedef struct { int type; CGPoint *points; } Element;
extern void CGPathApply(CGPathRef, void *, void (*)(void *, const Element *));
extern int checkGeometry(CFDictionaryRef, CFDictionaryRef, CGPathRef);
extern int puts(const char *);

static void visit(void *context, const Element *element) {
    int *count = context;
    if (element->type == 1 && *count >= 0)
        ++*count;
    if (element->type == 2 || element->type == 3)
        *count = -1;
}

int countLines(CGPathRef path) {
    int count = 0;
    CGPathApply(path, &count, visit);
    return count;
}

int main(void) {
    CFDictionaryRef dictionary = CGRectCreateDictionaryRepresentation((CGRect){{-3.25, 7.5}, {19, 4.125}});
    CFDictionaryRef empty = CFDictionaryCreate(0, 0, 0, 0, 0, 0);
    void *path = CGPathCreateMutable();
    if (!dictionary || !empty || !path)
        return 3;
    CGPathMoveToPoint(path, 0, 0, 0);
    CGPathAddCurveToPoint(path, 0, 0, 100, 100, 100, 100, 0);
    int status = checkGeometry(dictionary, empty, path);
    CFRelease(path);
    CFRelease(empty);
    CFRelease(dictionary);
    if (!status)
        puts("Swift rectangle round trip, missing keys and curve flattening passed");
    return status;
}
