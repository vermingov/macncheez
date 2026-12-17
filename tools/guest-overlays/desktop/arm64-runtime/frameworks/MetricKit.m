// SPDX-License-Identifier: GPL-3.0-or-later
#import "MetricKit.h"
#import <dispatch/dispatch.h>

// In-process storage only. The runtime can deliver measured guest diagnostics
// through the internal producer API. Do not invent historical device reports.
@implementation MXDiagnostic
- (instancetype)init {
    if ((self = [super init])) {
        _applicationVersion =
            [[[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] copy];
    }
    return self;
}
- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    if (_applicationVersion)
        result[@"applicationVersion"] = _applicationVersion;
    return result;
}
- (NSData *)JSONRepresentation {
    return [NSJSONSerialization dataWithJSONObject:self.dictionaryRepresentation
                                           options:0
                                             error:NULL];
}
@end

@implementation MXCrashDiagnostic
- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *result = [super.dictionaryRepresentation mutableCopy];
    if (_signal)
        result[@"signal"] = _signal;
    if (_exceptionType)
        result[@"exceptionType"] = _exceptionType;
    if (_exceptionCode)
        result[@"exceptionCode"] = _exceptionCode;
    if (_terminationReason)
        result[@"terminationReason"] = _terminationReason;
    return result;
}
@end

static NSDictionary *quantity(NSMeasurement *m) {
    return @{@"value" : @(m.doubleValue), @"unit" : m.unit.symbol};
}

@implementation MXHangDiagnostic
- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *result = [super.dictionaryRepresentation mutableCopy];
    if (_hangDuration)
        result[@"hangDuration"] = quantity(_hangDuration);
    return result;
}
@end
@implementation MXCPUExceptionDiagnostic
- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *result = [super.dictionaryRepresentation mutableCopy];
    if (_totalCPUTime)
        result[@"totalCPUTime"] = quantity(_totalCPUTime);
    if (_totalSampledTime)
        result[@"totalSampledTime"] = quantity(_totalSampledTime);
    return result;
}
@end
@implementation MXDiskWriteExceptionDiagnostic
- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *result = [super.dictionaryRepresentation mutableCopy];
    if (_totalWritesCaused)
        result[@"totalWritesCaused"] = quantity(_totalWritesCaused);
    return result;
}
@end

@implementation MXDiagnosticPayload
- (instancetype)initWithGuestDiagnostic:(MXDiagnostic *)diagnostic
                                   from:(NSDate *)begin
                                     to:(NSDate *)end {
    if (!begin || !end || [begin compare:end] == NSOrderedDescending)
        return nil;
    if ((self = [super init])) {
        _timeStampBegin = [begin copy];
        _timeStampEnd = [end copy];
        if ([diagnostic isKindOfClass:[MXCrashDiagnostic class]])
            _crashDiagnostics = @[ diagnostic ];
        else if ([diagnostic isKindOfClass:[MXHangDiagnostic class]])
            _hangDiagnostics = @[ diagnostic ];
        else if ([diagnostic isKindOfClass:[MXCPUExceptionDiagnostic class]])
            _cpuExceptionDiagnostics = @[ diagnostic ];
        else if ([diagnostic isKindOfClass:[MXDiskWriteExceptionDiagnostic class]])
            _diskWriteExceptionDiagnostics = @[ diagnostic ];
        else
            return nil;
    }
    return self;
}
- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    if (_timeStampBegin)
        result[@"timeStampBegin"] = @(_timeStampBegin.timeIntervalSince1970);
    if (_timeStampEnd)
        result[@"timeStampEnd"] = @(_timeStampEnd.timeIntervalSince1970);
    for (NSString *key in @[
             @"crashDiagnostics", @"hangDiagnostics", @"cpuExceptionDiagnostics",
             @"diskWriteExceptionDiagnostics"
         ]) {
        NSArray *items = [self valueForKey:key];
        if (items)
            result[key] = [items valueForKey:@"dictionaryRepresentation"];
    }
    return result;
}
- (NSData *)JSONRepresentation {
    return [NSJSONSerialization dataWithJSONObject:self.dictionaryRepresentation
                                           options:0
                                             error:NULL];
}
@end

@implementation MXMetricManager {
    NSHashTable *_subscribers;
    NSMutableArray *_diagnostics;
    NSMutableArray *_metrics;
}
+ (instancetype)sharedManager {
    static MXMetricManager *manager;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
      manager = [MXMetricManager new];
    });
    return manager;
}
- (instancetype)init {
    if ((self = [super init])) {
        _subscribers = [NSHashTable weakObjectsHashTable];
        _diagnostics = [NSMutableArray array];
        _metrics = [NSMutableArray array];
    }
    return self;
}
- (void)addSubscriber:(id<MXMetricManagerSubscriber>)subscriber {
    if (subscriber)
        @synchronized(self) {
            [_subscribers addObject:subscriber];
        }
}
- (void)removeSubscriber:(id<MXMetricManagerSubscriber>)subscriber {
    if (subscriber)
        @synchronized(self) {
            [_subscribers removeObject:subscriber];
        }
}
- (NSArray *)pastDiagnosticPayloads {
    @synchronized(self) {
        return [_diagnostics copy];
    }
}
- (NSArray *)pastPayloads {
    @synchronized(self) {
        return [_metrics copy];
    }
}
- (void)publishGuestDiagnostic:(MXDiagnosticPayload *)payload {
    if (!payload.timeStampBegin || !payload.timeStampEnd)
        return;
    NSArray *targets;
    @synchronized(self) {
        [_diagnostics addObject:payload];
        targets = _subscribers.allObjects;
    }
    for (id<MXMetricManagerSubscriber> target in targets) {
        if ([target respondsToSelector:@selector(didReceiveDiagnosticPayloads:)])
            [target didReceiveDiagnosticPayloads:@[ payload ]];
    }
}
@end
