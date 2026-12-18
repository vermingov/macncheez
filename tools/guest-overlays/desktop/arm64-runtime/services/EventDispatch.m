// SPDX-License-Identifier: GPL-3.0-or-later
#import <AppKit/AppKit.h>
#include <pthread.h>

@implementation NSApplication (EventDispatch)
// QUIRK: restore the current event before re-sending a key event. WebKit
// calls this setter before sendEvent:. Use Cocotron's own event storage
// and lock so currentEvent has the same lifetime as a dequeued event.
// Version range unknown. Test: check-detach.m.
// https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebKit/UIProcess/mac/WebViewImpl.mm#L5222
// https://github.com/darlinghq/darling-cocotron/blob/0ba89797a91326dba98c83fbfac9ae036e71df6f/AppKit/NSApplication.m#L2301
- (void)_setCurrentEvent:(NSEvent *)event {
    pthread_mutex_lock(_lock);
    _currentEvent = event;
    pthread_mutex_unlock(_lock);
}
@end
