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
