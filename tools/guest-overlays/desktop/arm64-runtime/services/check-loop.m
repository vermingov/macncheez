// SPDX-License-Identifier: GPL-3.0-or-later
#include <CoreFoundation/CoreFoundation.h>
#include <dispatch/dispatch.h>
#include <sys/select.h>
#include <poll.h>
#include <unistd.h>
#include <stdio.h>
#include <signal.h>
#include <errno.h>
#include <time.h>
#include <fcntl.h>
#include <sys/statvfs.h>
#include <sys/event.h>
#include <sys/socket.h>
#import <Foundation/Foundation.h>

int main(void) {
    @autoreleasepool {
        struct timespec begin, end;
        const struct timespec delay = { 0, 20000000 };
        if (clock_gettime(CLOCK_MONOTONIC, &begin) || nanosleep(&delay, NULL) ||
            clock_gettime(CLOCK_MONOTONIC, &end)) return 10;
        if ((end.tv_sec - begin.tv_sec) * 1000000000LL + end.tv_nsec - begin.tv_nsec < delay.tv_nsec)
            return 11;
        fprintf(stderr, "PASS monotonic guest sleep\n");
        struct statvfs directory, opened;
        int fd = open("/tmp", O_RDONLY);
        if (fd < 0 || statvfs("/tmp", &directory) || fstatvfs(fd, &opened)) {
            perror("guest volume");
            return 12;
        }
        close(fd);
        if (directory.f_flag != opened.f_flag || (directory.f_flag & ST_RDONLY)) return 13;
        NSURL *url = [NSURL fileURLWithPath:@"/tmp" isDirectory:YES];
        id readOnly = nil;
        if (![url getResourceValue:&readOnly forKey:NSURLVolumeIsReadOnlyKey error:NULL] ||
            ![readOnly isEqual:@NO]) return 14;
        fprintf(stderr, "PASS writable volume by path, descriptor and URL\n");

        int pair[2];
        if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair)) return 15;
        int queue = kqueue();
        if (queue < 0) return 16;
        struct kevent change, event;
        EV_SET(&change, pair[0], EVFILT_READ, EV_ADD | EV_CLEAR, 0, 0, NULL);
        if (kevent(queue, &change, 1, NULL, 0, NULL)) {
            perror("register socket");
            return 17;
        }
        const struct timespec limit = { 1, 0 };
        if (write(pair[1], "s", 1) != 1 || kevent(queue, NULL, 0, &event, 1, &limit) != 1 ||
            event.ident != pair[0] || event.filter != EVFILT_READ || event.data != 1) return 18;
        int passive = -1;
        socklen_t bytes = sizeof(passive);
        if (getsockopt(pair[0], SOL_SOCKET, SO_ACCEPTCONN, &passive, &bytes) ||
            bytes != sizeof(passive) || passive != 0) return 19;
        close(queue);
        close(pair[0]);
        close(pair[1]);
        fprintf(stderr, "PASS kqueue socket registration and read notification\n");

        int fds[2];
        if (pipe(fds)) return 1;
        sigset_t mask;
        sigemptyset(&mask);
        sigaddset(&mask, SIGUSR1);
        fd_set readSet;
        FD_ZERO(&readSet);
        FD_SET(fds[0], &readSet);
        const struct timespec shortWait = { 0, 10000000 };
        if (pselect(fds[0] + 1, &readSet, NULL, NULL, &shortWait, &mask) != 0 ||
            FD_ISSET(fds[0], &readSet)) return 2;
        struct pollfd ready = { .fd = fds[0], .events = POLLIN };
        if (poll(&ready, 1, 0) != 0 || ready.revents) return 7;
        if (write(fds[1], "X", 1) != 1) return 3;
        if (poll(&ready, 1, 100) != 1 || !(ready.revents & POLLIN)) return 8;
        FD_SET(fds[0], &readSet);
        if (pselect(fds[0] + 1, &readSet, NULL, NULL, &shortWait, NULL) != 1 ||
            !FD_ISSET(fds[0], &readSet)) return 4;
        close(fds[0]);
        close(fds[1]);
        fprintf(stderr, "PASS poll, pselect timeout, mask and readable pipe\n");
        __block int completed = 0;
        dispatch_async(dispatch_get_main_queue(), ^{ completed++; });
        for (int attempt = 0; attempt < 8 && !completed; attempt++)
            CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.1, true);
        if (completed != 1) return 5;
        fprintf(stderr, "PASS main dispatch delivery\n");
        if (CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false) != kCFRunLoopRunTimedOut)
            return 6;
        for (int i = 0; i < 10; ++i) {
            if (CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, true) != kCFRunLoopRunTimedOut) return 9;
        }
        fprintf(stderr, "PASS timed guest run loop\n");
        return 0;
    }
}
