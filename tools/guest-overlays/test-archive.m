// SPDX-License-Identifier: GPL-3.0-or-later
#include "foundation/Objects.h"
extern int checkArchive(NSData *, NSData *);
extern int puts(const char *);
int main(void) {
  @autoreleasepool {
    const unsigned char bytes[] = {7, 0, 6};
    NSData *sample = [NSData dataWithBytes:bytes length:sizeof(bytes)];
    NSData *archive = [NSKeyedArchiver archivedDataWithRootObject:sample];
    if (!archive)
      return 5;
    int status = checkArchive(archive, sample);
    if (!status)
      puts("Keyed archive round trip and invalid input rejection passed");
    return status;
  }
}
