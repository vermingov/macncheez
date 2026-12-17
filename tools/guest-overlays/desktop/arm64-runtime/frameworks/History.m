// SPDX-License-Identifier: GPL-3.0-or-later
#import "History.h"

// Stable guest labels. Only the identity of each key is significant here.
NSString *const CNContactStoreDidChangeNotification =
    @"CNContactStoreDidChangeNotification";
NSString *const CNLabelEmailiCloud = @"iCloud";
NSString *const CNLabelHome = @"home";
NSString *const CNLabelOther = @"other";
NSString *const CNLabelPhoneNumberHomeFax = @"home fax";
NSString *const CNLabelPhoneNumberMain = @"main";
NSString *const CNLabelPhoneNumberMobile = @"mobile";
NSString *const CNLabelPhoneNumberOtherFax = @"other fax";
NSString *const CNLabelPhoneNumberPager = @"pager";
NSString *const CNLabelPhoneNumberWorkFax = @"work fax";
NSString *const CNLabelPhoneNumberiPhone = @"iPhone";
NSString *const CNLabelSchool = @"school";
NSString *const CNLabelURLAddressHomePage = @"homepage";
NSString *const CNLabelWork = @"work";

@implementation CNChangeHistoryEvent
+ (BOOL)supportsSecureCoding {
  return YES;
}
- (id)copyWithZone:(NSZone *)zone {
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)coder {
  return [self init];
}
- (void)encodeWithCoder:(NSCoder *)coder {
}
- (void)acceptEventVisitor:(id<CNChangeHistoryEventVisitor>)visitor {
  [self doesNotRecognizeSelector:_cmd];
}
@end
@implementation CNChangeHistoryDropEverythingEvent
- (void)acceptEventVisitor:(id<CNChangeHistoryEventVisitor>)visitor {
  [visitor visitDropEverythingEvent:self];
}
@end
@implementation CNChangeHistoryDeleteContactEvent
- (instancetype)initWithDeletedIdentifier:(NSString *)identifier {
  if (!identifier.length)
    return nil;
  if ((self = [super init]))
    _contactIdentifier = [identifier copy];
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)coder {
  return [self
      initWithDeletedIdentifier:[coder
                                    decodeObjectOfClass:[NSString class]
                                                 forKey:@"contactIdentifier"]];
}
- (void)encodeWithCoder:(NSCoder *)coder {
  [coder encodeObject:_contactIdentifier forKey:@"contactIdentifier"];
}
- (void)acceptEventVisitor:(id<CNChangeHistoryEventVisitor>)visitor {
  [visitor visitDeleteContactEvent:self];
}
@end

@interface CNContact : NSObject
@end
@implementation CNChangeHistoryAddContactEvent
- (instancetype)initWithAddedContact:(CNContact *)contact
                           container:(NSString *)container {
  if (!contact)
    return nil;
  if ((self = [super init])) {
    _contact = contact;
    _containerIdentifier = [container copy];
  }
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)coder {
  return [self
      initWithAddedContact:[coder decodeObjectOfClass:[CNContact class]
                                               forKey:@"contact"]
                 container:[coder decodeObjectOfClass:[NSString class]
                                               forKey:@"containerIdentifier"]];
}
- (void)encodeWithCoder:(NSCoder *)coder {
  [coder encodeObject:_contact forKey:@"contact"];
  [coder encodeObject:_containerIdentifier forKey:@"containerIdentifier"];
}
- (void)acceptEventVisitor:(id<CNChangeHistoryEventVisitor>)visitor {
  [visitor visitAddContactEvent:self];
}
@end
@implementation CNChangeHistoryUpdateContactEvent
- (instancetype)initWithUpdatedContact:(CNContact *)contact {
  if (!contact)
    return nil;
  if ((self = [super init]))
    _contact = contact;
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)coder {
  return
      [self initWithUpdatedContact:[coder decodeObjectOfClass:[CNContact class]
                                                       forKey:@"contact"]];
}
- (void)encodeWithCoder:(NSCoder *)coder {
  [coder encodeObject:_contact forKey:@"contact"];
}
- (void)acceptEventVisitor:(id<CNChangeHistoryEventVisitor>)visitor {
  [visitor visitUpdateContactEvent:self];
}
@end
