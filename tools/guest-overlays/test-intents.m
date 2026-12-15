#include "Intents.h"
extern int puts(const char *);
int main(void) {
  @autoreleasepool {
    id intent = [NSObject new];
    id response = [NSObject new];
    NSUUID *uuid = [NSUUID UUID];
    if (![uuid UUIDString])
      return 4;
    id allocated = [INInteraction alloc];
    INInteraction *event = [allocated initWithIntent:intent response:response];
    if (!event.identifier || event.intent != intent ||
        event.intentResponse != response)
      return 1;
    event.direction = 2;
    if (event.direction != 2)
      return 2;
    __block int unavailable = 0;
    [event donateInteractionWithCompletion:^(NSError *err) {
      unavailable = err != (id)0;
    }];
    if (!unavailable)
      return 3;
    puts("INInteraction object, properties and unavailable-service error "
         "passed");
  }
  return 0;
}
