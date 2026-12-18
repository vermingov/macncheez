// SPDX-License-Identifier: GPL-3.0-or-later
// Exercise the Linux ABI used by the ARM64 libsystem_kernel backend.
// Darwin's public nanosleep uses clock_nanosleep instead of the relative
// syscall below. Test the latter directly to cover both guest paths.
#include <stdio.h>
#include <time.h>
#include <stdint.h>
#include <stdlib.h>
#include <unistd.h>
#include <sys/time.h>
#include <sys/stat.h>
#include <sys/mman.h>
#include <string.h>

static long linux_call5(long number, long a, long b, long c, long d, long e) {
    register long x0 __asm__("x0") = a;
    register long x1 __asm__("x1") = b;
    register long x2 __asm__("x2") = c;
    register long x3 __asm__("x3") = d;
    register long x4 __asm__("x4") = e;
    register long x8 __asm__("x8") = number;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x8) : "memory", "cc");
    return x0;
}

static long linux_call(long number, long a, long b, long c) {
    return linux_call5(number, a, b, c, 0, 0);
}

static int read_segment(void) {
    char path[] = "/tmp/mnc-segment.XXXXXX";
    const char text[] = "mapped segment";
    int fd = mkstemp(path);
    if (fd < 0 || unlink(path) || write(fd, text, sizeof(text)) != sizeof(text)) return 19;
    char *map = mmap(NULL, sizeof(text), PROT_READ, MAP_PRIVATE, fd, 0);
    if (map == MAP_FAILED || close(fd)) return 20;
    const int hints[] = { MADV_RANDOM, MADV_SEQUENTIAL, MADV_WILLNEED, MADV_NORMAL };
    for (unsigned i = 0; i < sizeof(hints) / sizeof(*hints); ++i) {
        if (madvise(map, sizeof(text), hints[i])) {
            perror("mapped file advice");
            return 21;
        }
        if (memcmp(map, text, sizeof(text))) return 22;
    }
    if (munmap(map, sizeof(text))) return 23;
    puts("PASS mapped file reads with random, sequential, will-need and normal advice");
    return 0;
}

static int timestamps(void) {
    char path[] = "/tmp/mnc-timestamps.XXXXXX";
    int fd = mkstemp(path);
    if (fd < 0) return 10;
    struct timeval times[2] = {{1700000000, 0}, {1700000001, 0}};
    struct stat status;
    if (utimes(path, times) || fstat(fd, &status) || status.st_mtime != times[1].tv_sec) {
        perror("utimes");
        return 11;
    }
    times[1].tv_sec++;
    if (futimes(fd, times) || stat(path, &status) || status.st_mtime != times[1].tv_sec) return 12;

    // Linux statx has the same 256-byte layout on both LP64 architectures.
    // Ask for mtime via a descriptor after removing its name.
    if (unlink(path)) return 13;
    enum { stat_extended = 291, empty_path = 0x1000, mtime = 0x40 };
    struct {
        uint32_t mask;
        unsigned char before_mtime[108];
        int64_t seconds;
        unsigned char tail[136];
    } buffer = {0};
    if (linux_call5(stat_extended, fd, (long)"", empty_path, mtime, (long)&buffer) ||
        !(buffer.mask & mtime) || buffer.seconds != times[1].tv_sec) return 14;
    if (linux_call5(stat_extended, fd, (long)"", empty_path, mtime, 0) != -14) return 15;
    close(fd);
    puts("PASS file timestamps by path and descriptor and Linux statx after unlink");
    return 0;
}

static int identity(void) {
    enum { linux_uname = 160, linux_prctl = 167, parent_pid = 173, set_name = 15, get_name = 16 };
    char fields[6][65] = {0};
    if (linux_call(parent_pid, 0, 0, 0) <= 0 ||
        linux_call(linux_uname, (long)fields, 0, 0) || strcmp(fields[0], "Linux")) return 16;
    char previous[16], name[16];
    if (linux_call(linux_prctl, get_name, (long)previous, 0) ||
        linux_call(linux_prctl, set_name, (long)"thread-1234567890", 0) ||
        linux_call(linux_prctl, get_name, (long)name, 0) ||
        linux_call(linux_prctl, set_name, (long)previous, 0) ||
        memcmp(name, "thread-12345678", 16)) return 17;
    if (linux_call(linux_prctl, set_name, 0, 0) != -14 ||
        linux_call(linux_prctl, get_name, 0, 0) != -14) return 18;
    puts("PASS parent process, host kernel information and thread name round trip");
    return 0;
}

int main(void) {
    // asm-generic/unistd.h and asm-generic/errno-base.h, not Darwin errno.
    enum { sleep_relative = 101, get_affinity = 123, bad_address = 14, invalid = 22 };
    struct timespec begin, end, duration = {0, 20000000}, remaining = {1, 2};
    long result;
    if (clock_gettime(CLOCK_MONOTONIC, &begin)) return 1;
    result = linux_call(sleep_relative, (long)&duration, (long)&remaining, 0);
    if (result || clock_gettime(CLOCK_MONOTONIC, &end)) {
        fprintf(stderr, "relative nanosleep result %ld\n", result);
        return 2;
    }
    if ((end.tv_sec - begin.tv_sec) * 1000000000LL + end.tv_nsec - begin.tv_nsec < duration.tv_nsec ||
        remaining.tv_sec != 1 || remaining.tv_nsec != 2) return 3;
    duration.tv_nsec = 1000000000;
    if (linux_call(sleep_relative, (long)&duration, 0, 0) != -invalid ||
        linux_call(sleep_relative, 0, 0, 0) != -bad_address) return 4;
    puts("PASS relative sleep, invalid duration and unreadable request");

    unsigned char mask[8192];
    memset(mask, 0xa5, sizeof(mask));
    result = linux_call(get_affinity, 0, sizeof(mask), (long)mask);
    if (result <= 0 || result > (long)sizeof(mask)) return 5;
    int count = 0;
    for (long i = 0; i < result; ++i) count += __builtin_popcount(mask[i]);
    if (!count) return 6;
    for (long i = result; i < (long)sizeof(mask); ++i)
        if (mask[i] != 0xa5) return 7;
    if (linux_call(get_affinity, 0, 1, (long)mask) != -invalid ||
        linux_call(get_affinity, 0, sizeof(mask), 0) != -bad_address) return 8;
    printf("PASS Linux affinity mask and byte count (%d available CPUs)\n", count);
    int error = timestamps();
    if (!error) error = identity();
    return error ? error : read_segment();
}
