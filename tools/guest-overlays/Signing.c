// SPDX-License-Identifier: GPL-3.0-or-later
#include "modules/Signing.h"
extern const void *CFDictionaryGetValue(const void *, const void *);
extern const void *CFStringCreateWithBytes(const void *, const unsigned char *,
                                          long, unsigned, unsigned char);
extern unsigned char CFEqual(const void *, const void *);
extern unsigned long CFGetTypeID(const void *);
extern unsigned long CFDataGetTypeID(void);
extern long CFDataGetLength(const void *);
extern const unsigned char *CFDataGetBytePtr(const void *);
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

// Only accept the CodeDirectory selected by the signature validator for
// this executable. Do not treat other slices or an absent digest as matches.
static int hashMatches(const void *info, const unsigned char *expected, long count) {
  if (count < 0)
    return 1;
  const void *actual = CFDictionaryGetValue(info, kSecCodeInfoUnique);
  if (!actual || !expected || count != 20 || CFGetTypeID(actual) != CFDataGetTypeID() ||
      CFDataGetLength(actual) != count)
    return 0;
  return __builtin_memcmp(CFDataGetBytePtr(actual), expected, 20) == 0;
}

extern int SecRequirementCreateWithString(const void *, unsigned, const void **);

static int checkCertificate(SecStaticCodeRef code, const void *expression) {
  const void *requirement = 0;
  int status = SecRequirementCreateWithString(expression, 0, &requirement);
  if (status || !requirement)
    return status ? status : internalError;
  status = SecStaticCodeCheckValidity(code, 0, requirement);
  CFRelease(requirement);
  return status;
}

// Match both Apple anchor and issuing and leaf certificate policies. The
// signature must already have passed the caller's requested validity flags.
static int checkCategories(SecStaticCodeRef code, unsigned categories) {
  if (!categories)
    return 0;
  if (categories & ~((1u << 3) | (1u << 6)))
    return requirementFailed;
  if (categories & (1u << 6)) {
    int status = checkCertificate(code, __builtin___CFStringMakeConstantString(
      "anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists "
      "and certificate leaf[field.1.2.840.113635.100.6.1.13] exists"));
    if (status != requirementFailed)
      return status;
  }
  if (categories & (1u << 3))
    return checkCertificate(code, __builtin___CFStringMakeConstantString(
      "anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.1] exists "
      "and certificate leaf[field.1.2.840.113635.100.6.1.12] exists"));
  return requirementFailed;
}

int validateIdentity(SecStaticCodeRef code, const unsigned char *identifier,
                     long idSize, const unsigned char *team, long teamSize,
                     const unsigned char *digest, long digestSize, unsigned categories) {
  const void *info = 0;
  int status = SecCodeCopySigningInformation(code, signingInformation, &info);
  if (status)
    return status;
  if (!info)
    return internalError;
  int match = (idSize >= 0 || teamSize >= 0 || digestSize >= 0 || categories) &&
              matches(info, kSecCodeInfoIdentifier, identifier, idSize) &&
              matches(info, kSecCodeInfoTeamIdentifier, team, teamSize) &&
              hashMatches(info, digest, digestSize);
  CFRelease(info);
  return match ? checkCategories(code, categories) : requirementFailed;
}
