// SPDX-License-Identifier: GPL-3.0-or-later
#include <errno.h>
#include <fcntl.h>
#include <sched.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>

int main(void) {
    char path[] = "/tmp/macncheez-mode.XXXXXX";
    int fd = mkstemp(path);
    if (fd < 0 || unlink(path)) return 1;
    struct stat status;
    if (fchmod(fd, 0400) || fstat(fd, &status) || (status.st_mode & 0777) != 0400) return 2;
    if (fchmod(fd, 0600) || fstat(fd, &status) || (status.st_mode & 0777) != 0600) return 3;
    if (close(fd) || fchmod(fd, 0600) != -1 || errno != EBADF) return 4;
    if (sched_yield()) return 5;
    puts("PASS guest descriptor permissions, closed descriptor and scheduler yield");
    return 0;
}
