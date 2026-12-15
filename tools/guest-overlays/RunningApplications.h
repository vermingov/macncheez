// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "FoundationABI.h"

@interface NSArray : NSObject
+ (instancetype)arrayWithObjects:(const id [])values count:(unsigned long)count;
- (unsigned long)count;
- (id)objectAtIndexedSubscript:(unsigned long)index;
- (signed char)isEqualToArray:(NSArray *)array;
@end
@interface NSRunningApplication : NSObject
+ (instancetype)currentApplication;
+ (instancetype)runningApplicationWithProcessIdentifier:(int)pid;
- (int)processIdentifier;
@end
@interface NSWorkspace : NSObject
+ (instancetype)sharedWorkspace;
- (NSArray *)runningApplications;
@end
@class NSURL;
@interface UTType : NSObject
- (NSString *)identifier;
@end
@interface NSWorkspace (ContentTypes)
- (NSURL *)URLForApplicationWithBundleIdentifier:(NSString *)identifier;
- (NSURL *)URLForApplicationToOpenContentType:(UTType *)type;
@end
