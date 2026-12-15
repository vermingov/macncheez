// SPDX-License-Identifier: GPL-3.0-or-later
#import "foundation/Objects.h"
@interface NSURL (LocalFile)
+ (instancetype)URLWithString:(NSString *)path;
@end
@interface NSString (Path)
+ (instancetype)stringWithUTF8String:(const char *)string;
@end
@interface NSURLRequest (LocalRequest)
+ (instancetype)requestWithURL:(NSURL *)url;
@end
@interface NSURLSession (Shared)
+ (instancetype)sharedSession;
@end
extern void checkTransfer(NSURLSession *, NSURLRequest *, NSURLRequest *);
extern void dispatch_main(void);
extern void exit(int) __attribute__((noreturn));
extern int puts(const char *);

__attribute__((swiftcall)) void finishTransferTest(NSData *bytes, int status) {
  if (status)
    exit(status);
  const char expected[] = "async-test";
  if (bytes.length != sizeof(expected) - 1 ||
      __builtin_memcmp(bytes.bytes, expected, sizeof(expected) - 1))
    exit(3);
  puts("Async URLSession loopback transfer and unsupported URL error passed");
  exit(0);
}

int main(int argc, char **argv) {
  if (argc != 2)
    return 4;
  @autoreleasepool {
    NSString *path = [NSString stringWithUTF8String:argv[1]];
    NSURL *file = [NSURL URLWithString:path];
    NSURL *missing = [NSURL URLWithString:@"fixture-unsupported://fixture.invalid/"];
    checkTransfer([NSURLSession sharedSession], [NSURLRequest requestWithURL:file],
                  [NSURLRequest requestWithURL:missing]);
    dispatch_main();
  }
}
