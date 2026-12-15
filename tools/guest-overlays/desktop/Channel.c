// SPDX-License-Identifier: GPL-3.0-or-later
#include <stdatomic.h>
#include <stdbool.h>
#include "Channel.h"

extern const char *getenv(const char *);
extern int unsetenv(const char *);
extern int getpid(void);
extern int open(const char *, int, ...);
extern int close(int);
extern int dup(int);
extern int dup2(int, int);
extern int fcntl(int, int, ...);
extern long read(int, void *, size_t);
extern long write(int, const void *, size_t);
extern int socket(int, int, int);
extern int connect(int, const void *, unsigned);
extern int setsockopt(int, int, int, const void *, unsigned);
struct pollfd {
    int fd;
    short events, revents;
};
extern int poll(struct pollfd *, unsigned, int);
enum { F_SETFD = 2, FD_CLOEXEC = 1, SOL_SOCKET = 0xffff, SO_NOSIGPIPE = 0x1022, POLLIN = 1 };

static int channel = -1, owner;
static atomic_flag busy = ATOMIC_FLAG_INIT;

// The rootless launcher forwards only the three standard descriptors.
// Reserve the private socket for this process and restore GUI stdin to EOF.
static int takeStdin(void) {
    unsetenv("DARLING_DESKTOP_STDIN");
    int null = open("/dev/null", 0);
    if (null < 0)
        return -1;
    int fd = dup(0);
    int reset = dup2(null, 0);
    close(null);
    if (reset < 0 && fd >= 0) {
        close(fd);
        return -1;
    }
    return fd;
}

static int connectChild(const char *path) {
    // Darling uses the Darwin sockaddr_un layout, including sun_len.
    enum { AF_UNIX = 1, SOCK_SEQPACKET = 5 };
    struct {
        unsigned char len, family;
        char path[104];
    } address = {.family = AF_UNIX};
    size_t length = 0;
    while (length < sizeof(address.path) && path[length]) {
        address.path[length] = path[length];
        ++length;
    }
    unsetenv("DARLING_CHILD_DESKTOP");
    if (!length || length == sizeof(address.path) || address.path[0] != '/')
        return -1;
    address.len = 2 + length + 1;
    int fd = socket(AF_UNIX, SOCK_SEQPACKET, 0);
    if (fd >= 0 && connect(fd, &address, address.len) < 0) {
        close(fd);
        return -1;
    }
    return fd;
}

__attribute__((constructor)) static void connectDesktop(void) {
    const char *enabled = getenv("DARLING_DESKTOP_STDIN");
    const char *path = getenv("DARLING_CHILD_DESKTOP");
    int fd = -1;
    if (enabled && enabled[0] == '1' && !enabled[1])
        fd = takeStdin();
    else if (path)
        fd = connectChild(path);
    if (fd < 0)
        return;
    int one = 1;
    if (fcntl(fd, F_SETFD, FD_CLOEXEC) < 0 ||
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one)) < 0) {
        close(fd);
        return;
    }
    owner = getpid();
    channel = fd;
}

long DarlingDesktopExchange(const void *request, size_t size, void *out, size_t capacity) {
    if (!request || !size || !out || !capacity || getpid() != owner || atomic_flag_test_and_set(&busy))
        return -1;
    long n = -1;
    if (channel >= 0) {
        struct pollfd ready = {channel, POLLIN, 0};
        int timeout = *(const unsigned char *)request == 'R' ? 85000 : 5000;
        if (write(channel, request, size) == (long)size && poll(&ready, 1, timeout) == 1 &&
            (ready.revents & POLLIN))
            n = read(channel, out, capacity);
        if (n <= 0) {
            close(channel);
            channel = -1;
        }
    }
    atomic_flag_clear(&busy);
    return n;
}
