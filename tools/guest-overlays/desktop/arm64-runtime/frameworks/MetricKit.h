// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import <Foundation/Foundation.h>

@interface MXDiagnostic : NSObject
@property(readonly, copy) NSString *applicationVersion;
- (NSDictionary *)dictionaryRepresentation;
- (NSData *)JSONRepresentation;
@end
@interface MXCrashDiagnostic : MXDiagnostic
@property(readonly, copy) NSNumber *signal;
@property(readonly, copy) NSNumber *exceptionType;
@property(readonly, copy) NSNumber *exceptionCode;
@property(readonly, copy) NSString *terminationReason;
@end
@interface MXHangDiagnostic : MXDiagnostic
@property(readonly, copy) NSMeasurement *hangDuration;
@end
@interface MXCPUExceptionDiagnostic : MXDiagnostic
@property(readonly, copy) NSMeasurement *totalCPUTime;
@property(readonly, copy) NSMeasurement *totalSampledTime;
@end
@interface MXDiskWriteExceptionDiagnostic : MXDiagnostic
@property(readonly, copy) NSMeasurement *totalWritesCaused;
@end

@interface MXDiagnosticPayload : NSObject
@property(readonly, copy) NSDate *timeStampBegin, *timeStampEnd;
@property(readonly, copy) NSArray *crashDiagnostics, *hangDiagnostics;
@property(readonly, copy) NSArray *cpuExceptionDiagnostics, *diskWriteExceptionDiagnostics;
- (NSDictionary *)dictionaryRepresentation;
- (NSData *)JSONRepresentation;
@end

@protocol MXMetricManagerSubscriber <NSObject>
@optional
- (void)didReceiveDiagnosticPayloads:(NSArray *)payloads;
- (void)didReceiveMetricPayloads:(NSArray *)payloads;
@end

@interface MXMetricManager : NSObject
+ (instancetype)sharedManager;
- (void)addSubscriber:(id<MXMetricManagerSubscriber>)subscriber;
- (void)removeSubscriber:(id<MXMetricManagerSubscriber>)subscriber;
@property(readonly, copy) NSArray *pastDiagnosticPayloads, *pastPayloads;
@end
