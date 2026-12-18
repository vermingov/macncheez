// SPDX-License-Identifier: GPL-3.0-or-later
#include <errno.h>
#include <spawn.h>
#include <stdio.h>
#include <sys/event.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static int watch(int queue, pid_t pid) {
    struct kevent event;
    EV_SET(&event, pid, EVFILT_PROC, EV_ADD | EV_ONESHOT, NOTE_EXIT, 0, NULL);
    return kevent(queue, &event, 1, NULL, 0, NULL);
}

int main(void) {
    int queue = kqueue(), input[2];
    if (queue < 0 || pipe(input)) return 1;
    // Keep the child alive until registration completes, even on a slow host.
    posix_spawn_file_actions_t actions;
    if (posix_spawn_file_actions_init(&actions) ||
        posix_spawn_file_actions_adddup2(&actions, input[0], STDIN_FILENO) ||
        posix_spawn_file_actions_addclose(&actions, input[1])) return 2;
    char *args[] = {"/bin/cat", NULL};
    pid_t pid;
    if (posix_spawn(&pid, args[0], &actions, NULL, args, environ)) return 3;
    posix_spawn_file_actions_destroy(&actions);
    close(input[0]);
    int added = watch(queue, pid);
    close(input[1]);
    struct timespec deadline = {5, 0};
    struct kevent event;
    int count = kevent(queue, NULL, 0, &event, 1, &deadline);
    int status;
    if (waitpid(pid, &status, 0) != pid || !WIFEXITED(status) || WEXITSTATUS(status)) return 4;
    if (added || count != 1 || event.ident != (uintptr_t)pid ||
        event.filter != EVFILT_PROC || !(event.fflags & NOTE_EXIT)) return 5;
    // An expired PID and a closed queue are different errors.
    if (watch(queue, pid) != -1 || errno != ESRCH) return 6;
    close(queue);
    if (watch(queue, getpid()) != -1 || errno != EBADF) return 7;
    puts("PASS EVFILT_PROC live exit, reaped child and closed queue");
    return 0;
}
