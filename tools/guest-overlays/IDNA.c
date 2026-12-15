// SPDX-License-Identifier: GPL-3.0-or-later
#include "modules/IDNA.h"
typedef struct {
  short size;
  signed char transitional, reserved;
  unsigned errors;
  int padding[2];
} IDNAInfo;
extern void *uidna_openUTS46(unsigned, int *);
extern void uidna_close(void *);
extern int uidna_nameToASCII_UTF8(const void *, const char *, int, char *, int,
                                  IDNAInfo *, int *);
extern void *malloc(unsigned long);
extern void free(void *);

const char *asciiHost(const unsigned char *source, long size) {
  if (!source || size <= 0 || size > __INT_MAX__)
    return 0;
  int status = 0;
  enum { checkBidi = 4, checkContextJ = 8, nontransitional = 16 };
  void *idna = uidna_openUTS46(checkBidi | checkContextJ | nontransitional, &status);
  if (!idna || status > 0)
    return 0;
  // A DNS name fits in 255 bytes. Reserve one byte for the C terminator.
  char *result = malloc(256);
  if (result) {
    IDNAInfo info = {.size = sizeof(IDNAInfo)};
    int count = uidna_nameToASCII_UTF8(idna, (const char *)source, (int)size,
                                       result, 256, &info, &status);
    if (status > 0 || info.errors || count <= 0 || count >= 256) {
      free(result);
      result = 0;
    } else {
      result[count] = 0;
    }
  }
  uidna_close(idna);
  return result;
}

void releaseHost(const char *host) { free((void *)host); }
