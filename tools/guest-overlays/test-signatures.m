// SPDX-License-Identifier: GPL-3.0-or-later
#import "FoundationABI.h"
extern int puts(const char*);
@interface NSMethodSignature : NSObject
+ (instancetype)signatureWithObjCTypes:(const char *)types;
- (unsigned long)numberOfArguments;
- (const char *)methodReturnType;
@end
@interface NSObject (Signatures)
- (NSMethodSignature *)methodSignatureForSelector:(SEL)action;
@end
@interface Example : NSObject
- (void)take:(int)value;
@end
@implementation Example
- (void)take:(int)value {}
@end
int main(void) {
    @autoreleasepool {
        Example *obj = [Example new];
        NSMethodSignature *a = [obj methodSignatureForSelector:@selector(take:)];
        if (!a || a.numberOfArguments != 3 || a.methodReturnType[0] != 'v') return 1;
        if (a != [obj methodSignatureForSelector:@selector(take:)]) return 2;
        NSMethodSignature *b;
        @autoreleasepool {
            char types[] = "q16@0:8";
            b = [NSMethodSignature signatureWithObjCTypes:types];
            types[0]='d';
            NSMethodSignature *c = [NSMethodSignature signatureWithObjCTypes:types];
            if (b==c || b.methodReturnType[0]!='q' || c.methodReturnType[0]!='d') return 3;
        }
        if (b != [NSMethodSignature signatureWithObjCTypes:"q16@0:8"] || b.numberOfArguments != 2) return 4;
        if ([obj methodSignatureForSelector:0]) return 5;
        puts("Repeated signatures reused parsed metadata and distinguished changed encodings");
    }
}
