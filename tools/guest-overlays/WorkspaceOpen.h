// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "RunningApplications.h"

@interface NSURL : NSObject
+ (instancetype)fileURLWithPath:(NSString *)path isDirectory:(signed char)flag;
- (NSURL *)absoluteURL;
@end
@interface NSAppleEventDescriptor : NSObject
- (const void *)aeDesc;
@end
@interface NSWorkspaceOpenConfiguration : NSObject
+ (instancetype)configuration;
@property(strong) NSAppleEventDescriptor *appleEvent;
@property(copy) NSArray *arguments;
@property(copy) NSDictionary *environment;
- (unsigned)_launchFlags;
@end
typedef void (^WorkspaceHandler)(NSRunningApplication *, NSError *);
@interface NSWorkspace (Open)
- (void)openApplicationAtURL:(NSURL *)url configuration:(NSWorkspaceOpenConfiguration *)config
           completionHandler:(WorkspaceHandler)handler;
- (void)openURLs:(NSArray *)urls withApplicationAtURL:(NSURL *)url
   configuration:(NSWorkspaceOpenConfiguration *)config completionHandler:(WorkspaceHandler)handler;
@end
