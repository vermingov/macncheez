// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
typedef const struct __SecStaticCode *SecStaticCodeRef;
typedef const struct __SecCode *SecCodeRef;
typedef enum __attribute__((flag_enum)) SecCSFlags : unsigned { kSecCSDefaultFlags = 0 } SecCSFlags;
extern int SecStaticCodeCheckValidity(SecStaticCodeRef, unsigned, const void *);
extern int SecCodeCheckValidity(SecCodeRef, unsigned, const void *);
extern int SecCodeCopyStaticCode(SecCodeRef, unsigned, SecStaticCodeRef *)
    __attribute__((swift_private));
extern int SecCodeCopySigningInformation(SecStaticCodeRef, unsigned, const void **);
extern const void *const kSecCodeInfoIdentifier;
extern const void *const kSecCodeInfoTeamIdentifier;
extern const void *const kSecCodeInfoUnique;
extern int validateIdentity(SecStaticCodeRef, const unsigned char *, long,
                            const unsigned char *, long, const unsigned char *, long, unsigned);
extern SecStaticCodeRef copyStaticIdentity(SecCodeRef, int *) __attribute__((cf_returns_retained));
