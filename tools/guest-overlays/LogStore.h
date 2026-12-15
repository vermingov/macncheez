// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "FoundationABI.h"

@interface NSObject (LogTypes)
+ (Class)class;
@end
@interface OSLogStore : NSObject
- (id)entriesEnumeratorWithOptions:(unsigned long)options
                         position:(id)position
                        predicate:(id)predicate
                            error:(NSError **)error;
@end
@interface OSLogEntry : NSObject
@end
@interface NSArray : NSObject
+ (instancetype)arrayWithObjects:(const id [])objects count:(unsigned long)count;
- (id)objectEnumerator;
@end

#define SWIFT __attribute__((swiftcall))
#define CONTEXT __attribute__((swift_context))
#define THROWS __attribute__((swift_error_result))
#define SYMBOL(name) __asm__("_" name)

SWIFT void *getEntries(unsigned long options, id position, id predicate,
                       CONTEXT OSLogStore *store, THROWS void **error)
    SYMBOL("$sSo10OSLogStoreC0A0E10getEntries4with2at8matchings11AnySequenceVy"
           "So0A5EntryCGSo0A17EnumeratorOptionsV_So0A8PositionCSgSo11NSPredicateCSgtKF");
extern const void *swift_getObjCClassMetadata(Class);
