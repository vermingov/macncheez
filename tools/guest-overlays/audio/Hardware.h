// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../FoundationABI.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
#pragma clang assume_nonnull begin
@interface NSLock : NSObject
- (void)lock;
- (void)unlock;
@end
typedef struct { unsigned selector, scope, element; } HardwareAddress;
enum {
    GuestSystemObject = 1, GuestDevices = 'dev#', GuestDefaultInput = 'dIn ', GuestDefaultOutput = 'dOut',
    GuestStreams = 'stm#', GuestAlive = 'livn', GuestDirection = 'sdir', GuestGlobal = 'glob'
};
extern int AudioObjectGetPropertyDataSize(unsigned, const HardwareAddress *, unsigned, const void *_Nullable,
                                          unsigned *);
extern int AudioObjectGetPropertyData(unsigned, const HardwareAddress *, unsigned, const void *_Nullable,
                                      unsigned *, void *);
extern int readDeviceUID(unsigned object, void (^callback)(const char *));
#pragma clang assume_nonnull end
