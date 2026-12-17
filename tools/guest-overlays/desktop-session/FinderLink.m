// SPDX-License-Identifier: GPL-3.0-or-later
// Request launch of an installed bundle using its dedicated runtime profile.
// No command line or path from the guest is interpreted by the desktop.
#import <Foundation/Foundation.h>
#import <fcntl.h>
#import <unistd.h>

int main(void) {
    @autoreleasepool {
        NSString *token = [[[NSBundle mainBundle] infoDictionary] objectForKey:@"MacnCheezLink"];
        if ([token length] != 32 || [token rangeOfString:@"/"].location != NSNotFound) return 1;
        NSString *request = [@"/Users/Shared/.macncheez-open-" stringByAppendingString:token];
        int fd = open([request fileSystemRepresentation], O_CREAT|O_EXCL|O_WRONLY, 0600);
        if (fd < 0) return 1;
        close(fd);
        return 0;
    }
}
