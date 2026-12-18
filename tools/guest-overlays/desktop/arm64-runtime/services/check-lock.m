// SPDX-License-Identifier: GPL-3.0-or-later
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

int main(void) {
    char name[] = "/tmp/macncheez-lock.XXXXXX";
    int fd = mkstemp(name);
    if (fd < 0 || unlink(name)) return 1;
    struct flock lock = {.l_start = 4096, .l_len = 8, .l_type = F_WRLCK, .l_whence = SEEK_SET};
    if (fcntl(fd, F_SETLK, &lock)) {
        perror("F_SETLK");
        return 2;
    }
    int ready[2];
    if (pipe(ready)) return 3;
    pid_t pid = fork();
    if (pid < 0) return 4;
    if (pid == 0) {
        close(ready[0]);
        struct flock conflict = lock;
        if (fcntl(fd, F_GETLK, &conflict) || conflict.l_type != F_WRLCK ||
            conflict.l_start != 4096 || conflict.l_len != 8) _exit(5);
        if (!fcntl(fd, F_SETLK, &lock) || (errno != EACCES && errno != EAGAIN)) _exit(6);
        if (write(ready[1], "Y", 1) != 1) _exit(7);
        if (fcntl(fd, F_SETLKW, &lock)) _exit(8);
        _exit(0);
    }
    close(ready[1]);
    char c;
    int signalled = read(ready[0], &c, 1) == 1 && c == 'Y';
    lock.l_type = F_UNLCK;
    if (fcntl(fd, F_SETLK, &lock)) return 9;
    int status;
    if (waitpid(pid, &status, 0) != pid || !WIFEXITED(status)) return 10;
    if (WEXITSTATUS(status)) return WEXITSTATUS(status);
    if (!signalled) return 11;
    lock.l_type = F_WRLCK;
    if (fcntl(fd, F_GETLK, &lock) || lock.l_type != F_UNLCK) return 12;
    puts("PASS record lock contention, query, blocking acquisition and release on child exit");
    return 0;
}
