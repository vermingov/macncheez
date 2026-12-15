// SPDX-License-Identifier: GPL-3.0-or-later
- (id)key { return objc_getAssociatedObject(self, &keySlot); }
- (NSString *)keySpace { return objc_getAssociatedObject(self, &spaceSlot); }
- (id)value { return objc_getAssociatedObject(self, &valueSlot); }
- (NSString *)stringValue {
    id value = self.value;
    return [value isKindOfClass:[NSString class]] ? value : nil;
}
- (NSString *)commonKey {
    id key = self.key;
    return [self.keySpace isEqualToString:AVMetadataKeySpaceCommon] &&
        [key isKindOfClass:[NSString class]] ? key : nil;
}
- (NSString *)identifier {
    NSString *identifier = objc_getAssociatedObject(self, &identifierSlot);
    if (identifier)
        return identifier;
    NSString *key = self.commonKey;
    if ([key isEqualToString:AVMetadataCommonKeyTitle])
        return AVMetadataCommonIdentifierTitle;
    if ([key isEqualToString:AVMetadataCommonKeyDescription])
        return AVMetadataCommonIdentifierDescription;
    return nil;
}
