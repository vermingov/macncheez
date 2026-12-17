// SPDX-License-Identifier: GPL-3.0-or-later
#include <stdbool.h>
#include "Channel.h"

extern unsigned getuid(void);
extern const void *CFNumberCreate(const void *, long, const void *);
extern const void *CFStringCreateWithCString(const void *, const char *, unsigned);
extern const void *CFDictionaryCreate(const void *, const void **, const void **, long, const void *, const void *);
extern void CFRelease(const void *);
extern const void *const kCFBooleanTrue, *const kCFBooleanFalse;
extern const char kCFTypeDictionaryKeyCallBacks, kCFTypeDictionaryValueCallBacks;
#define CFSTR(x) __builtin___CFStringMakeConstantString(x)
enum { Session = 1, OnConsole = 2, LoginDone = 4, Seat = 8, Supported = 16, Granted = 32 };
typedef struct {
    unsigned op, flags, uid, seat;
    char name[256];
} Reply;
_Static_assert(sizeof(Reply) == 272, "Desktop protocol layout");

static bool query(unsigned char op, Reply *out) {
    return DarlingDesktopExchange(&op, 1, out, sizeof(*out)) == sizeof(*out) && out->op == op;
}

static bool accessAllowed(unsigned char op) {
    Reply reply;
    return query(op, &reply) && (reply.flags & (Supported | Granted)) == (Supported | Granted);
}

// A grant for sending events never implies permission to monitor other apps.
bool CGPreflightListenEventAccess(void) { return accessAllowed('L'); }
bool CGPreflightPostEventAccess(void) { return accessAllowed('P'); }
bool CGRequestPostEventAccess(void) { return accessAllowed('R'); }

const void *CGSessionCopyCurrentDictionary(void) {
    Reply reply;
    if (!query('S', &reply) || !(reply.flags & Session) || reply.uid != getuid() ||
        !reply.name[0] || reply.name[255])
        return NULL;
    const void *keys[] = {
        CFSTR("kCGSSessionUserIDKey"), CFSTR("kCGSSessionUserNameKey"),
        CFSTR("kCGSSessionOnConsoleKey"), CFSTR("kCGSessionLoginDoneKey"),
        CFSTR("kCGSSessionConsoleSetKey")
    };
    long long user = reply.uid, seat = reply.seat;
    const void *values[] = {
        CFNumberCreate(NULL, 4, &user), CFStringCreateWithCString(NULL, reply.name, 0x08000100),
        reply.flags & OnConsole ? kCFBooleanTrue : kCFBooleanFalse,
        reply.flags & LoginDone ? kCFBooleanTrue : kCFBooleanFalse,
        reply.flags & Seat ? CFNumberCreate(NULL, 4, &seat) : NULL
    };
    const void *result = NULL;
    if (values[0] && values[1] && (!(reply.flags & Seat) || values[4]))
        result = CFDictionaryCreate(NULL, keys, values, values[4] ? 5 : 4,
                                    &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    if (values[0]) CFRelease(values[0]);
    if (values[1]) CFRelease(values[1]);
    if (values[4]) CFRelease(values[4]);
    return result;
}
