// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

// Operations need their own observation state. Keep it attached to the
// operation over transitions between queued, executing and finished.
static char operationObservations;
@implementation NSOperation (OperationObservation)
- (void *)observationInfo {
    return objc_getAssociatedObject(self, &operationObservations);
}
- (void)setObservationInfo:(void *)info {
    objc_setAssociatedObject(self, &operationObservations, (id)info, OBJC_ASSOCIATION_ASSIGN);
}
@end

// This runtime does not run a tracing collector. In that mode callers
// manage the returned buffer using the ordinary malloc family.
#include <stdlib.h>
void *NSAllocateCollectable(NSUInteger size, NSUInteger options) { return calloc(1, size); }

void *NSReallocateCollectable(void *buffer, NSUInteger size, NSUInteger options) {
    return buffer ? realloc(buffer, size) : NSAllocateCollectable(size, options);
}
