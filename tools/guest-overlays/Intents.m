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

@interface NSObject (Copy)
- (id)copy;
@end

@implementation INImage {
    NSData *_data;
}
+ (instancetype)imageWithImageData:(NSData *)data {
    if (!data) return 0;
    INImage *image = [self new];
    image->_data = [(id)data copy];
    return image;
}
@end

@implementation INPersonHandle
- (instancetype)initWithValue:(NSString *)value type:(long)type {
    return [self initWithValue:value type:type label:0];
}
- (instancetype)initWithValue:(NSString *)value type:(long)type label:(NSString *)label {
    if ((self = [super init])) {
        _value = [value copy];
        _label = [label copy];
        _type = type;
    }
    return self;
}
@end

@implementation INPerson
- (instancetype)initWithPersonHandle:(INPersonHandle *)handle nameComponents:(NSPersonNameComponents *)components
                         displayName:(NSString *)displayName image:(INImage *)image
                   contactIdentifier:(NSString *)contactID customIdentifier:(NSString *)customID {
    if ((self = [super init])) {
        _personHandle = handle;
        _nameComponents = [(id)components copy];
        _displayName = [displayName copy];
        _image = image;
        _contactIdentifier = [contactID copy];
        _customIdentifier = [customID copy];
    }
    return self;
}
@end

@implementation INIntent
@end

@implementation INSendMessageIntent
- (instancetype)initWithRecipients:(NSArray *)recipients outgoingMessageType:(long)type
                           content:(NSString *)content speakableGroupName:(INSpeakableString *)group
            conversationIdentifier:(NSString *)conversation serviceName:(NSString *)service
                            sender:(INPerson *)sender attachments:(NSArray *)attachments {
    if ((self = [super init])) {
        _recipients = [(id)recipients copy];
        _outgoingMessageType = type;
        _content = [content copy];
        _speakableGroupName = group;
        _conversationIdentifier = [conversation copy];
        _serviceName = [service copy];
        _sender = sender;
        _attachments = [(id)attachments copy];
    }
    return self;
}
@end
