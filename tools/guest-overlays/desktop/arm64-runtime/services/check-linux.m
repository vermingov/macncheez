// SPDX-License-Identifier: GPL-3.0-or-later
// Exercise the Linux ABI used by the ARM64 libsystem_kernel backend.
// Darwin's public nanosleep uses clock_nanosleep instead of the relative
// syscall below. Test the latter directly to cover both guest paths.
#include <stdio.h>
#include <time.h>
#include <stdint.h>
#include <string.h>

static long linux_call(long number, long a, long b, long c) {
    register long x0 __asm__("x0") = a;
    register long x1 __asm__("x1") = b;
    register long x2 __asm__("x2") = c;
    register long x8 __asm__("x8") = number;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x1), "r"(x2), "r"(x8) : "memory", "cc");
    return x0;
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
    return 0;
}
