// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../FoundationABI.h"
@class NSCoder;
@protocol NSCopying
- (id)copyWithZone:(void *)zone;
@end
@protocol NSCoding
- (void)encodeWithCoder:(NSCoder *)coder;
- (instancetype)initWithCoder:(NSCoder *)coder;
@end
@protocol NSSecureCoding <NSCoding>
+ (signed char)supportsSecureCoding;
@end
@interface NSObject (Content)
+ (Class)class;
- (id)copy;
@end
@interface NSAttributedString : NSObject
- (instancetype)initWithString:(NSString *)text;
@property(readonly) NSString *string;
@end
@interface AXCustomContent : NSObject <NSCopying, NSSecureCoding>
+ (instancetype)customContentWithLabel:(NSString *)label value:(NSString *)value;
+ (instancetype)customContentWithAttributedLabel:(NSAttributedString *)label
                                attributedValue:(NSAttributedString *)value;
@property(readonly,copy) NSString *label;
@property(readonly,copy) NSString *value;
@property(readonly,copy) NSAttributedString *attributedLabel;
@property(readonly,copy) NSAttributedString *attributedValue;
@property unsigned long importance;
@end
