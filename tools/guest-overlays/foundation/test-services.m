// SPDX-License-Identifier: GPL-3.0-or-later
#import "../FoundationABI.h"
extern int puts(const char *);
extern void *dlopen(const char *, int), *dlsym(void *, const char *);
extern int dlclose(void *);
@interface NSObject (Introspection)
+ (Class)class;
@end
@interface NSNetService : NSObject
@end
@interface NSNetServiceBrowser : NSObject
@end
int main(void) {
    @autoreleasepool {
        void *network = dlopen("/System/Library/Frameworks/CFNetwork.framework/CFNetwork", 2 | 0x100);
        if (!network) return 1;
        if (dlsym(network, "OBJC_CLASS_$_NSNetService") != (__bridge void *)[NSNetService class]) return 2;
        if (dlsym(network, "OBJC_CLASS_$_NSNetServiceBrowser") != (__bridge void *)[NSNetServiceBrowser class]) return 3;
        if (dlclose(network)) return 4;
        puts("CFNetwork and Foundation expose the same guest network service classes");
    }
}
