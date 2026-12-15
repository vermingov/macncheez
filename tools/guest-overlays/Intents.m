#include "Intents.h"
// Linux has no Siri donation store. Report featureUnsupported to the caller.
static void unavailable(InteractionCompletion completion) {
  if (completion)
    completion([NSError errorWithDomain:@"NSCocoaErrorDomain"
                                   code:3328
                               userInfo:(id)0]);
}
@implementation INInteraction
- (instancetype)initWithIntent:(id)intent response:(id)response {
  self = [super init];
  if (self) {
    _intent = intent;
    _intentResponse = response;
    _identifier = [[NSUUID UUID] UUIDString];
  }
  return self;
}
- (long)intentHandlingStatus {
  return 0;
}
- (void)donateInteractionWithCompletion:(InteractionCompletion)completion {
  unavailable(completion);
}
+ (void)deleteAllInteractionsWithCompletion:(InteractionCompletion)completion {
  unavailable(completion);
}
+ (void)deleteInteractionsWithIdentifiers:(id)ids
                               completion:(InteractionCompletion)completion {
  unavailable(completion);
}
+ (void)deleteInteractionsWithGroupIdentifier:(NSString *)group
                                   completion:
                                       (InteractionCompletion)completion {
  unavailable(completion);
}
@end
