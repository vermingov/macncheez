// SPDX-License-Identifier: GPL-3.0-or-later
#include <stdatomic.h>
#include <stdbool.h>
#include <stddef.h>

extern const char *getenv(const char *);
extern int unsetenv(const char *);
extern int getpid(void);
extern unsigned getuid(void);
extern int open(const char *, int, ...);
extern int close(int);
extern int dup(int);
extern int dup2(int, int);
extern int fcntl(int, int, ...);
extern long read(int, void *, size_t);
extern long write(int, const void *, size_t);
extern int setsockopt(int, int, int, const void *, unsigned);
struct pollfd { int fd; short events, revents; };
extern int poll(struct pollfd *, unsigned, int);
extern const void *CFNumberCreate(const void *, long, const void *);
extern const void *CFStringCreateWithCString(const void *, const char *, unsigned);
extern const void *CFDictionaryCreate(const void *, const void **, const void **, long, const void *, const void *);
extern void CFRelease(const void *);
extern const void *const kCFBooleanTrue, *const kCFBooleanFalse;
extern const char kCFTypeDictionaryKeyCallBacks, kCFTypeDictionaryValueCallBacks;
#define CFSTR(x) __builtin___CFStringMakeConstantString(x)
enum { F_SETFD = 2, FD_CLOEXEC = 1, SOL_SOCKET = 0xffff, SO_NOSIGPIPE = 0x1022, POLLIN = 1 };
enum { Session = 1, OnConsole = 2, LoginDone = 4, Seat = 8, Supported = 16, Granted = 32 };
typedef struct {
    unsigned op, flags, uid, seat;
    char name[256];
} Reply;
_Static_assert(sizeof(Reply) == 272, "Desktop protocol layout");

static int channel = -1, owner;
static atomic_flag busy = ATOMIC_FLAG_INIT;

// The rootless launcher forwards only the three standard descriptors.
// Reserve the private socket for this process and restore GUI stdin to EOF.
__attribute__((constructor))
static void connectDesktop(void) {
    const char *enabled = getenv("DARLING_DESKTOP_STDIN");
    if (!enabled || enabled[0] != '1' || enabled[1])
        return;
    unsetenv("DARLING_DESKTOP_STDIN");
    int null = open("/dev/null", 0);
    if (null < 0)
        return;
    int fd = dup(0);
    int reset = dup2(null, 0);
    close(null);
    if (fd < 0)
        return;
    int one = 1;
    if (reset < 0 || fcntl(fd, F_SETFD, FD_CLOEXEC) < 0 ||
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one)) < 0) {
        close(fd);
        return;
    }
    owner = getpid();
    channel = fd;
}

static bool query(unsigned char op, Reply *out) {
    if (getpid() != owner || atomic_flag_test_and_set(&busy))
        return false;
    bool ok = false;
    if (channel >= 0) {
        struct pollfd ready = { channel, POLLIN, 0 };
        ok = write(channel, &op, 1) == 1 &&
             poll(&ready, 1, op == 'R' ? 85000 : 5000) == 1 &&
             (ready.revents & POLLIN) && read(channel, out, sizeof(*out)) == sizeof(*out) &&
             out->op == op;
        if (!ok) {
            close(channel);
            channel = -1;
        }
    }
    atomic_flag_clear(&busy);
    return ok;
}

static bool accessAllowed(unsigned char op) {
    Reply reply;
    return query(op, &reply) && (reply.flags & (Supported | Granted)) == (Supported | Granted);
}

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
