// SPDX-License-Identifier: GPL-3.0-or-later
#import "Preferences.h"
extern int checkStorage(NSUserDefaults *);
extern int puts(const char *);
int main(void) {
    @autoreleasepool {
        NSUserDefaults *store = [[NSUserDefaults alloc] initWithSuiteName:[NSUUID UUID].UUIDString];
        int result = checkStorage(store);
        [store removeObjectForKey:@"flag"];
        [store removeObjectForKey:@"ratio"];
        [store removeObjectForKey:@"choice"];
        if (!result) puts("SwiftUI preference bindings, raw values and attributed color exchange passed");
        return result;
    }
}
