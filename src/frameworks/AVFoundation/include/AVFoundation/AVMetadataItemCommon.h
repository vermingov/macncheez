// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
typedef NSString *AVMetadataIdentifier;
extern NSString *const AVMetadataCommonIdentifierTitle;
extern NSString *const AVMetadataCommonIdentifierDescription;
@interface AVMetadataItem (Common)
@property(nonatomic, readonly) AVMetadataIdentifier identifier;
@property(nonatomic, readonly) NSString *keySpace;
@property(nonatomic, readonly) id key;
@property(nonatomic, readonly) NSString *commonKey;
@property(nonatomic, readonly) id value;
@property(nonatomic, readonly) NSString *stringValue;
@end
