// SPDX-License-Identifier: GPL-3.0-or-later
#import "Commands.h"
@interface NSEvent : NSObject
+ (instancetype)keyEventWithType:(unsigned long)type location:(CGPoint)point modifierFlags:(unsigned long)flags
                       timestamp:(double)timestamp windowNumber:(long)window context:(id)context
                      characters:(NSString *)characters charactersIgnoringModifiers:(NSString *)plain
                       isARepeat:(signed char)repeat keyCode:(unsigned short)code;
@end
static inline _Bool tryEscape(NSView *scope, unsigned long flags) {
    id escape = [NSEvent keyEventWithType:10 location:(CGPoint){0} modifierFlags:flags timestamp:1
                            windowNumber:0 context:0 characters:@"\033" charactersIgnoringModifiers:@"\033"
                               isARepeat:0 keyCode:53];
    return [scope performKeyEquivalent:escape];
}
