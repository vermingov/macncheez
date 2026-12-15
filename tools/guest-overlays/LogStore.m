// SPDX-License-Identifier: GPL-3.0-or-later
#include "LogStore.h"

@interface NSEnumerator : NSObject
- (NSArray *)allObjects;
@end

// Swift metadata requests return a pointer and its current initialization state.
typedef struct {
  const void *type;
  unsigned long state;
} MetadataResponse;
extern const char sequenceDescriptor SYMBOL("$sSTMp");
extern const void *swift_conformsToProtocol(const void *, const void *);
SWIFT MetadataResponse arrayType(unsigned long request, const void *element)
    SYMBOL("$sSaMa");
SWIFT void *bridgeArray(NSArray *objects, const void *element)
    SYMBOL("$sSa10FoundationE36_unconditionallyBridgeFromObjectiveCySayxGSo7NSArrayCSgFZ");
SWIFT void *eraseSequence(void **value, const void *element, const void *sequence,
                          const void *witness)
    SYMBOL("$ss11AnySequenceVyAByxGqd__c7ElementQyd__RszSTRd__lufC");
SWIFT void *bridgeError(NSError *error)
    SYMBOL("$s10Foundation22_convertNSErrorToErrorys0E0_pSo0C0CSgF");

SWIFT void *getEntries(unsigned long options, id position, id predicate,
                       CONTEXT OSLogStore *store, THROWS void **error) {
  NSError *failure = 0;
  NSEnumerator *entries = [store entriesEnumeratorWithOptions:options
                                                    position:position
                                                   predicate:predicate
                                                       error:&failure];
  if (!entries) {
    *error = bridgeError(failure);
    return 0;
  }

  // Materialize the filtered snapshot once. Let the guest's Swift runtime
  // construct Array<OSLogEntry> and AnySequence<OSLogEntry> and own the data.
  const void *entry = swift_getObjCClassMetadata([OSLogEntry class]);
  const void *array = arrayType(0, entry).type;
  const void *witness = swift_conformsToProtocol(array, &sequenceDescriptor);
  if (!witness) {
    *error = bridgeError([NSError errorWithDomain:@"NSCocoaErrorDomain"
                                             code:3328 userInfo:0]);
    return 0;
  }
  void *values = bridgeArray([entries allObjects], entry);
  return eraseSequence(&values, entry, array, witness);
}
