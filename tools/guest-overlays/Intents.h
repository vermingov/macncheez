#pragma once
#include "FoundationABI.h"
typedef void (^InteractionCompletion)(NSError *);

@interface INInteraction : NSObject
- (instancetype)initWithIntent:(id)intent response:(id)response;
@property(nonatomic, readonly, strong) id intent;
@property(nonatomic, readonly, strong) id intentResponse;
@property(nonatomic, copy) NSString *identifier;
@property(nonatomic, copy) NSString *groupIdentifier;
@property(nonatomic, copy) id dateInterval;
@property(nonatomic) long direction;
@property(nonatomic, readonly) long intentHandlingStatus;
- (void)donateInteractionWithCompletion:(InteractionCompletion)completion;
+ (void)deleteAllInteractionsWithCompletion:(InteractionCompletion)completion;
+ (void)deleteInteractionsWithIdentifiers:(id)identifiers
                               completion:(InteractionCompletion)completion;
+ (void)deleteInteractionsWithGroupIdentifier:(NSString *)group
                                   completion:(InteractionCompletion)completion;
@end

@class NSData, NSArray, NSPersonNameComponents, INSpeakableString;
@interface INImage : NSObject
+ (instancetype)imageWithImageData:(NSData *)data;
@end
@interface INPersonHandle : NSObject
- (instancetype)initWithValue:(NSString *)value type:(long)type;
- (instancetype)initWithValue:(NSString *)value type:(long)type label:(NSString *)label;
@property(readonly,copy) NSString *value, *label;
@property(readonly) long type;
@end
@interface INPerson : NSObject
- (instancetype)initWithPersonHandle:(INPersonHandle *)handle nameComponents:(NSPersonNameComponents *)components
                         displayName:(NSString *)displayName image:(INImage *)image
                   contactIdentifier:(NSString *)contactID customIdentifier:(NSString *)customID;
@property(readonly,strong) INPersonHandle *personHandle;
@property(readonly,copy) NSPersonNameComponents *nameComponents;
@property(readonly,copy) NSString *displayName, *contactIdentifier, *customIdentifier;
@property(readonly,strong) INImage *image;
@end
@interface INIntent : NSObject
@end
@interface INSendMessageIntent : INIntent
- (instancetype)initWithRecipients:(NSArray *)recipients outgoingMessageType:(long)type
                           content:(NSString *)content speakableGroupName:(INSpeakableString *)group
            conversationIdentifier:(NSString *)conversation serviceName:(NSString *)service
                            sender:(INPerson *)sender attachments:(NSArray *)attachments;
@property(readonly,copy) NSArray *recipients, *attachments;
@property(readonly,copy) NSString *content, *conversationIdentifier, *serviceName;
@property(readonly,strong) INSpeakableString *speakableGroupName;
@property(readonly,strong) INPerson *sender;
@property(readonly) long outgoingMessageType;
@end
