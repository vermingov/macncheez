// SPDX-License-Identifier: GPL-3.0-or-later
#import "Hardware.h"

@interface NSString (UID)
- (const char *)UTF8String;
@end

int readDeviceUID(unsigned object, void (^callback)(const char *)) {
    HardwareAddress address = {'uid ', GuestGlobal, 0};
    const void *value = 0;
    unsigned size = sizeof(value);
    int status = AudioObjectGetPropertyData(object, &address, 0, 0, &size, &value);
    if (status) return status;
    if (!value || size != sizeof(value)) return -50;
    NSString *uid = (__bridge_transfer NSString *)value;
    const char *text = [uid UTF8String];
    if (!text) return -50;
    callback(text);
    return 0;
}
