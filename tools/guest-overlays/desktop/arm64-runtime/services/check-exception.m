// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#include <stdio.h>
__attribute__((noinline)) void fail(void) {
    [NSException raise:NSInvalidArgumentException format:@"bad argument"];
}
int main(void) {
    @autoreleasepool {
        @try { fail(); }
        @catch (NSException* e) {
            if (![e.name isEqual:NSInvalidArgumentException])return 1;
            fprintf(stderr, "PASS caught exception\n");
            return 0;
        }
    }
    return 2;
}
