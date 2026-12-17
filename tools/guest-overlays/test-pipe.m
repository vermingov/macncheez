// SPDX-License-Identifier: GPL-3.0-or-later
#include "foundation/Objects.h"
extern int pipe(int *);
extern long read(int, void *, unsigned long);
extern int close(int);
extern int checkRead(NSFileHandle *);
extern int checkWrite(NSFileHandle *);
extern int puts(const char *);

int main(void) {
  @autoreleasepool {
    int pair[2];
    if (pipe(pair))
      return 1;
    NSFileHandle *handle = [[NSFileHandle alloc] initWithFileDescriptor:pair[1]
                                                        closeOnDealloc:1];
    if (checkWrite(handle))
      return 2;
    unsigned char bytes[8];
    const unsigned char expected[] = {3, 10, 0, 60, 10, 0, 60};
    long count = read(pair[0], bytes, sizeof(bytes));
    close(pair[0]);
    if (count != sizeof(expected) || __builtin_memcmp(bytes, expected, sizeof(expected)))
      return 3;
    if (pipe(pair))
      return 4;
    handle = [[NSFileHandle alloc] initWithFileDescriptor:pair[1] closeOnDealloc:1];
    if (checkWrite(handle))
      return 5;
    NSFileHandle *reader = [[NSFileHandle alloc] initWithFileDescriptor:pair[0] closeOnDealloc:1];
    int result = checkRead(reader);
    if (result)
      return 10 + result;
    puts("FileHandle array, slice, bounded reads, EOF and closed-pipe errors passed");
  }
  return 0;
}
