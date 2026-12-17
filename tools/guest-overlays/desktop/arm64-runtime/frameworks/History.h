// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import <Foundation/Foundation.h>
@class CNContact, CNChangeHistoryAddContactEvent,
    CNChangeHistoryDeleteContactEvent;
@class CNChangeHistoryDropEverythingEvent, CNChangeHistoryUpdateContactEvent;

@protocol CNChangeHistoryEventVisitor <NSObject>
- (void)visitAddContactEvent:(CNChangeHistoryAddContactEvent *)event;
- (void)visitDeleteContactEvent:(CNChangeHistoryDeleteContactEvent *)event;
- (void)visitDropEverythingEvent:(CNChangeHistoryDropEverythingEvent *)event;
- (void)visitUpdateContactEvent:(CNChangeHistoryUpdateContactEvent *)event;
@end

@interface CNChangeHistoryEvent : NSObject <NSCopying, NSSecureCoding>
- (void)acceptEventVisitor:(id<CNChangeHistoryEventVisitor>)visitor;
@end
@interface CNChangeHistoryDropEverythingEvent : CNChangeHistoryEvent
@end
@interface CNChangeHistoryDeleteContactEvent : CNChangeHistoryEvent
@property(readonly, copy) NSString *contactIdentifier;
- (instancetype)initWithDeletedIdentifier:(NSString *)identifier;
@end
@interface CNChangeHistoryAddContactEvent : CNChangeHistoryEvent
@property(readonly, strong) CNContact *contact;
@property(readonly, copy) NSString *containerIdentifier;
- (instancetype)initWithAddedContact:(CNContact *)contact
                           container:(NSString *)container;
@end
@interface CNChangeHistoryUpdateContactEvent : CNChangeHistoryEvent
@property(readonly, strong) CNContact *contact;
- (instancetype)initWithUpdatedContact:(CNContact *)contact;
@end
