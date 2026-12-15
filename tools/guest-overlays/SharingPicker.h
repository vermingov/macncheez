// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "FoundationABI.h"
typedef signed char BOOL;
@class SCStream, SCContentFilter, NSNumber;
@interface NSArray : NSObject
- (unsigned long)count;
- (id)objectAtIndexedSubscript:(unsigned long)i;
+ (instancetype)arrayWithObjects:(const id [])values count:(unsigned long)n;
@end
@interface SCContentSharingPickerConfiguration : NSObject
@property unsigned long allowedPickerModes;
@property(copy) NSArray *excludedWindowIDs;
@property(copy) NSArray *excludedBundleIDs;
@property BOOL allowsChangingSelectedContent;
- (id)copyWithZone:(void *)zone;
@end
@interface SCContentSharingPicker : NSObject
+ (instancetype)sharedPicker;
@property(getter=isActive) BOOL active;
@property(copy) SCContentSharingPickerConfiguration *defaultConfiguration;
@property(copy) NSNumber *maximumStreamCount;
- (void)setConfiguration:(SCContentSharingPickerConfiguration *)config forStream:(SCStream *)stream;
- (void)addObserver:(id)observer;
- (void)removeObserver:(id)observer;
- (void)present;
- (void)presentPickerUsingContentStyle:(long)style;
- (void)presentPickerForStream:(SCStream *)stream;
- (void)presentPickerForStream:(SCStream *)stream usingContentStyle:(long)style;
@end
@protocol SCContentSharingPickerObserver
- (void)contentSharingPicker:(SCContentSharingPicker *)picker didCancelForStream:(SCStream *)stream;
- (void)contentSharingPicker:(SCContentSharingPicker *)picker didUpdateWithFilter:(SCContentFilter *)filter forStream:(SCStream *)stream;
- (void)contentSharingPickerStartDidFailWithError:(NSError *)error;
@end
// Optional guest UI provider. Absence of the provider never grants access.
@protocol DarlingDisplaySelection
+ (long)chooseDisplay:(unsigned)display width:(long)width height:(long)height hasNext:(BOOL)next;
@end
