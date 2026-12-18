// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

// Darling's foundation/src/NSTask.m stores the working directory on this
// concrete subclass. A missing path leaves the spawn actions unchanged.
@interface NSConcreteTask : NSTask
@end

@implementation NSConcreteTask (DirectoryURL)
- (void)setCurrentDirectoryURL:(NSURL *)directory {
    if (directory) {
        [super setCurrentDirectoryURL:directory];
        return;
    }
    self.currentDirectoryPath = nil;
}

- (NSURL *)currentDirectoryURL {
    NSString *directory = self.currentDirectoryPath;
    return directory ? [NSURL fileURLWithPath:directory isDirectory:YES] : nil;
}
@end
