// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../FoundationABI.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
extern id objc_getAssociatedObject(id, const void *);
extern void objc_setAssociatedObject(id, const void *, id, unsigned long);
extern int objc_sync_enter(id);
extern int objc_sync_exit(id);
extern long OAGMakeUniqueID(void);
static inline const void *observerKey(void) { return @selector(darlingSubgraphObserverStorage); }
static inline id _Nullable lockedState(void *_Nonnull graph) {
    id owner = (__bridge id)graph;
    objc_sync_enter(owner);
    return objc_getAssociatedObject(owner, observerKey());
}
static inline void storeState(void *_Nonnull graph, id _Nonnull value) {
    objc_setAssociatedObject((__bridge id)graph, observerKey(), value, 1 /* retain nonatomic */);
}
static inline void unlockState(void *_Nonnull graph) {
    objc_sync_exit((__bridge id)graph);
}
