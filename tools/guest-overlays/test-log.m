// SPDX-License-Identifier: GPL-3.0-or-later
#include "LogStore.h"

extern int puts(const char *);
extern void swift_release(void *);
extern void swift_errorRelease(void *);
SWIFT long underestimatedCount(void *sequence, const void *element)
    SYMBOL("$ss11AnySequenceV19underestimatedCountSivg");

SWIFT void *makeIterator(void *sequence, const void *element)
    SYMBOL("$ss11AnySequenceV12makeIterators0aD0VyxGyF");
SWIFT void nextEntry(__attribute__((swift_indirect_result)) void **result,
                     void *iterator, const void *element)
    SYMBOL("$ss11AnyIteratorV4nextxSgyF");

// A controlled store keeps this test independent of the user's logs.
@interface FixtureStore : OSLogStore
@property(nonatomic, strong) OSLogEntry *marker;
@property(nonatomic, strong) OSLogEntry *other;
@end
@implementation FixtureStore
- (id)entriesEnumeratorWithOptions:(unsigned long)options
                         position:(id)position
                        predicate:(id)predicate
                            error:(NSError **)error {
  if (options == 1 && position == self.marker && predicate == self.marker)
    return [@[self.marker, self.other] objectEnumerator];
  return [super entriesEnumeratorWithOptions:options position:position
                                   predicate:predicate error:error];
}
@end

int main(void) {
  @autoreleasepool {
    FixtureStore *store = [FixtureStore new];
    store.marker = [OSLogEntry new];
    store.other = [OSLogEntry new];
    void *error = 0;
    void *sequence = getEntries(2, 0, 0, store, &error);
    if (!error)
      return 1;
    swift_errorRelease(error);
    error = 0;
    sequence = getEntries(1, store.marker, store.marker, store, &error);
    if (error || !sequence)
      return 2;
    const void *entry = swift_getObjCClassMetadata([OSLogEntry class]);
    if (underestimatedCount(sequence, entry) != 2)
      return 3;
    void *iterator = makeIterator(sequence, entry);
    // Sequence.makeIterator consumes the sequence reference.
    for (unsigned index = 0; index < 3; ++index) {
      void *result = 0;
      nextEntry(&result, iterator, entry);
      id actual = (__bridge_transfer id)result;
      id expected = index == 0 ? store.marker : index == 1 ? store.other : 0;
      if (actual != expected)
        return 4;
    }
    swift_release(iterator);
    puts("OSLogStore Swift sequence and thrown error passed");
  }
  return 0;
}
