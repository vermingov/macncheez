#include "Intents.h"
@interface NSArray : NSObject
+ (instancetype)arrayWithObjects:(const id [])values count:(unsigned long)n;
- (unsigned long)count;
- (id)firstObject;
@end
@interface NSString (Compare)
- (signed char)isEqualToString:(NSString *)value;
@end
@interface NSData : NSObject
+ (instancetype)dataWithBytes:(const void *)bytes length:(unsigned long)length;
@end
extern int puts(const char *);
int main(void) {
  @autoreleasepool {
    INPersonHandle *handle = [[INPersonHandle alloc] initWithValue:@"fixture" type:0];
    INImage *image = [INImage imageWithImageData:[NSData dataWithBytes:"123" length:3]];
    INPerson *person = [[INPerson alloc] initWithPersonHandle:handle nameComponents:0
        displayName:@"Test" image:image contactIdentifier:0 customIdentifier:@"person"];
    INSendMessageIntent *intent = [[INSendMessageIntent alloc] initWithRecipients:@[person]
        outgoingMessageType:1 content:@"sample" speakableGroupName:0 conversationIdentifier:@"group"
        serviceName:0 sender:person attachments:@[]];
    if (!image || intent.sender.image != image || intent.recipients.firstObject != person ||
        ![intent.sender.personHandle.value isEqualToString:@"fixture"] ||
        ![intent.content isEqualToString:@"sample"] || intent.outgoingMessageType != 1 ||
        intent.attachments.count || intent.serviceName) return 5;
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
