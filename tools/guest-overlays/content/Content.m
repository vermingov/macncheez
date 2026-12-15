// SPDX-License-Identifier: GPL-3.0-or-later
#import "Content.h"

@interface NSCoder : NSObject
- (void)encodeObject:(id)object forKey:(NSString *)key;
- (void)encodeInteger:(long)integer forKey:(NSString *)key;
- (id)decodeObjectOfClass:(Class)type forKey:(NSString *)key;
- (long)decodeIntegerForKey:(NSString *)key;
@end
@implementation AXCustomContent
- (instancetype)initWithAttributedLabel:(NSAttributedString *)label value:(NSAttributedString *)value {
    if (!label || !value) return 0;
    if ((self = [super init])) {
        _attributedLabel = [label copy];
        _attributedValue = [value copy];
    }
    return self;
}
+ (instancetype)customContentWithLabel:(NSString *)label value:(NSString *)value {
    return [self customContentWithAttributedLabel:[[NSAttributedString alloc] initWithString:label]
                                 attributedValue:[[NSAttributedString alloc] initWithString:value]];
}
+ (instancetype)customContentWithAttributedLabel:(NSAttributedString *)label
                                attributedValue:(NSAttributedString *)value {
    return [[self alloc] initWithAttributedLabel:label value:value];
}
- (NSString *)label { return _attributedLabel.string; }
- (NSString *)value { return _attributedValue.string; }
- (id)copyWithZone:(void *)zone {
    AXCustomContent *content = [AXCustomContent customContentWithAttributedLabel:_attributedLabel
                                                                attributedValue:_attributedValue];
    content.importance = self.importance;
    return content;
}
+ (signed char)supportsSecureCoding { return 1; }
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_attributedLabel forKey:@"label"];
    [coder encodeObject:_attributedValue forKey:@"value"];
    [coder encodeInteger:self.importance forKey:@"importance"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSAttributedString *label = [coder decodeObjectOfClass:[NSAttributedString class] forKey:@"label"];
    NSAttributedString *value = [coder decodeObjectOfClass:[NSAttributedString class] forKey:@"value"];
    if ((self = [self initWithAttributedLabel:label value:value]))
        self.importance = [coder decodeIntegerForKey:@"importance"];
    return self;
}
@end
