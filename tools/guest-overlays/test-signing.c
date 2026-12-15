// SPDX-License-Identifier: GPL-3.0-or-later
#include "modules/Signing.h"
extern int puts(const char *);
extern void CFRelease(const void *);
extern const void *CFURLCreateFromFileSystemRepresentation(const void *,
    const unsigned char *, long, unsigned char);
extern int SecStaticCodeCreateWithPath(const void *, unsigned, SecStaticCodeRef *);
extern int checkRequirements(SecStaticCodeRef, const char *, int);

static int checkPath(const char *path, const char *identity, int bundle) {
  const void *url = CFURLCreateFromFileSystemRepresentation(
      0, (const unsigned char *)path, __builtin_strlen(path), bundle);
  if (!url)
    return 8;
  SecStaticCodeRef code = 0;
  int status = SecStaticCodeCreateWithPath(url, 0, &code);
  CFRelease(url);
  if (status || !code)
    return 9;
  int result = checkRequirements(code, identity, bundle);
  CFRelease(code);
  return result;
}

int main(int argc, char **argv) {
  if (argc != 4)
    return 10;
  int status = checkPath(argv[1], argv[2], 1);
  if (!status)
    status = checkPath(argv[3], argv[2], 0);
  if (!status)
    puts("On-disk signature, identifier, team mismatch and unsigned rejection passed");
  return status;
}
