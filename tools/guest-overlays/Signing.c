// SPDX-License-Identifier: GPL-3.0-or-later
#include "modules/Signing.h"
extern const void *CFDictionaryGetValue(const void *, const void *);
extern const void *CFStringCreateWithBytes(const void *, const unsigned char *,
                                          long, unsigned, unsigned char);
extern unsigned char CFEqual(const void *, const void *);
extern void CFRelease(const void *);

enum { utf8 = 0x08000100, signingInformation = 1 << 1,
       requirementFailed = -67050, internalError = -2070 };

SecStaticCodeRef copyStaticIdentity(SecCodeRef code, int *status) {
  SecStaticCodeRef result = 0;
  *status = SecCodeCopyStaticCode(code, 0, &result);
  return result;
}

static int matches(const void *info, const void *key, const unsigned char *text, long size) {
  if (size < 0)
    return 1; // No constraint of this kind.
  const void *actual = CFDictionaryGetValue(info, key);
  if (!actual || !text || !size)
    return 0;
  // Swift retains the UTF-8 bytes for the duration of this call. Compare
  // the full string including embedded zeroes, never a C-string prefix.
  const void *expected = CFStringCreateWithBytes(0, text, size, utf8, 0);
  if (!expected)
    return 0;
  int equal = CFEqual(actual, expected);
  CFRelease(expected);
  return equal;
}

int validateIdentity(SecStaticCodeRef code, const unsigned char *identifier,
                     long idSize, const unsigned char *team, long teamSize) {
  const void *info = 0;
  int status = SecCodeCopySigningInformation(code, signingInformation, &info);
  if (status)
    return status;
  if (!info)
    return internalError;
  int match = (idSize >= 0 || teamSize >= 0) &&
              matches(info, kSecCodeInfoIdentifier, identifier, idSize) &&
              matches(info, kSecCodeInfoTeamIdentifier, team, teamSize);
  CFRelease(info);
  return match ? 0 : requirementFailed;
}
