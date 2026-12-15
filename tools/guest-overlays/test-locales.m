// SPDX-License-Identifier: GPL-3.0-or-later
#import "modules/Bundle.h"
@interface NSBundle (Load)
+ (instancetype)mainBundle;
@end
extern int checkLanguages(NSBundle *bundle);
extern int puts(const char *);
int main(void) {
    @autoreleasepool {
        int result = checkLanguages([NSBundle mainBundle]);
        if (result) return result;
        puts("Bundle language order, Danish UTF-8 table, missing values and empty preferences passed");
    }
}
