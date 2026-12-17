// SPDX-License-Identifier: GPL-3.0-or-later
#include <stdbool.h>
extern bool CGPreflightListenEventAccess(void);
extern bool CGPreflightPostEventAccess(void);
extern const void *CGSessionCopyCurrentDictionary(void);
extern const void *CFDictionaryGetValue(const void *, const void *);
extern unsigned char CFNumberGetValue(const void *, long, void *);
extern long CFStringGetLength(const void *);
extern const void *const kCFBooleanTrue, *const kCFBooleanFalse;
extern void CFRelease(const void *);
extern unsigned getuid(void);
extern int puts(const char *);
#define GET(key) CFDictionaryGetValue(info, __builtin___CFStringMakeConstantString(key))

int main(int argc, char **argv) {
    if (CGPreflightListenEventAccess() || CGPreflightPostEventAccess())
        return 1;
    const void *info = CGSessionCopyCurrentDictionary();
    if (argc > 1 && argv[1][0] == '-') {
        if (info) return 2;
        puts("Missing desktop connection did not manufacture a session or permission");
        return 0;
    }
    if (!info) return 3;
    const void *user = GET("kCGSSessionUserIDKey"), *name = GET("kCGSSessionUserNameKey");
    const void *console = GET("kCGSSessionOnConsoleKey"), *login = GET("kCGSessionLoginDoneKey");
    long long uid;
    if (!user || !CFNumberGetValue(user, 4, &uid) || uid != getuid()) return 4;
    if (!name || CFStringGetLength(name) < 1) return 5;
    if (console != kCFBooleanTrue && console != kCFBooleanFalse) return 6;
    if (login != kCFBooleanTrue) return 7;
    CFRelease(info);
    if (CGPreflightListenEventAccess() || CGPreflightPostEventAccess()) return 8;
    puts("Current graphical login and non-prompting input preflight passed");
    return 0;
}
