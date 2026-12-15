// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "Panels.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
#pragma clang assume_nonnull begin
@interface NSCoder : NSObject
- (signed char)allowsKeyedCoding;
- (signed char)containsValueForKey:(NSString *)key;
- (CGRect)decodeRectForKey:(NSString *)key;
- (CGSize)decodeSizeForKey:(NSString *)key;
- (int)decodeIntForKey:(NSString *)key;
- (NSError *_Nullable)error;
@end
@interface NSView (Hosting)
- (void)setBounds:(CGRect)bounds;
- (void)setAutoresizingMask:(unsigned long)value;
- (unsigned long)autoresizingMask;
- (void)setHidden:(signed char)value;
- (signed char)isHidden;
@end
extern _Bool configureArchive(NSView *, NSCoder *);
#pragma clang assume_nonnull end
