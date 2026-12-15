// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
@interface AVMutableMetadataItem (Common)
@property(nonatomic, copy) AVMetadataIdentifier identifier;
@property(nonatomic, copy) NSString *keySpace;
@property(nonatomic, copy) id key;
@property(nonatomic, copy) id value;
#ifdef DARLING_NIGHTLY_METADATA
@property(nonatomic, readonly) NSString *commonKey;
@property(nonatomic, readonly) NSString *stringValue;
#endif
@end
