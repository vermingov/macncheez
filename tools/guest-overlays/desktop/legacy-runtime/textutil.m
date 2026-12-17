// SPDX-License-Identifier: GPL-3.0-or-later
// Read-only RTF to UTF-8 conversion for terminal clients.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>
@interface NSAttributedString (ReadRTF)
- (id)initWithRTF:(NSData *)data documentAttributes:(NSDictionary **)attributes;
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        BOOL convert = NO, output = NO;
        const char *path = NULL;
        for (int i = 1; i < argc; i++) {
            if ((!strcmp(argv[i], "-convert") || !strcmp(argv[i], "-cat")) && i + 1 < argc && !strcmp(argv[i + 1], "txt")) {
                convert = YES;
                i++;
            } else if (!strcmp(argv[i], "-stdout")) {
                output = YES;
            } else if (argv[i][0] != '-' && !path) {
                path = argv[i];
            } else {
                path = NULL;
                break;
            }
        }
        if (!output || !convert || !path) {
            fprintf(stderr, "Usage: textutil -convert txt -stdout file.rtf\n");
            return 64;
        }
        NSData *bytes = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:path]];
        if (bytes.length < 5 || memcmp(bytes.bytes, "{\\rtf", 5))
            return 65;
        NSAttributedString *doc = [[NSAttributedString alloc] initWithRTF:bytes
                                                       documentAttributes:NULL];
        NSData *text = [doc.string dataUsingEncoding:NSUTF8StringEncoding];
        if (!text.length || fwrite(text.bytes, 1, text.length, stdout) != text.length)
            return 1;
        [doc release];
        return 0;
    }
}
