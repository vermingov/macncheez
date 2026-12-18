// SPDX-License-Identifier: GPL-3.0-or-later
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <spawn.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static int in_directory(const char *expected) {
    char path[PATH_MAX];
    return getcwd(path, sizeof(path)) && !strcmp(path, expected);
}

int main(void) {
    int root = open("/", O_RDONLY);
    if (root < 0 || chdir("/private/tmp") || !in_directory("/private/tmp")) return 1;
    if (chdir("missing-directory") != -1 || errno != ENOENT ||
        fchdir(-1) != -1 || errno != EBADF || !in_directory("/private/tmp")) return 2;
    if (fchdir(root) || close(root) || !in_directory("/")) return 3;

    // Run pwd in a different directory without changing the parent.
    int output[2];
    posix_spawn_file_actions_t actions;
    if (pipe(output) || posix_spawn_file_actions_init(&actions) ||
        posix_spawn_file_actions_addchdir_np(&actions, "/private/tmp") ||
        posix_spawn_file_actions_adddup2(&actions, output[1], STDOUT_FILENO) ||
        posix_spawn_file_actions_addclose(&actions, output[0])) return 4;
    pid_t pid;
    char *args[] = {"/bin/pwd", NULL};
    if (posix_spawn(&pid, args[0], &actions, NULL, args, environ)) return 5;
    posix_spawn_file_actions_destroy(&actions);
    close(output[1]);
    char line[PATH_MAX] = {0};
    ssize_t n = read(output[0], line, sizeof(line) - 1);
    close(output[0]);
    int status;
    if (waitpid(pid, &status, 0) != pid || !WIFEXITED(status) || WEXITSTATUS(status)) return 6;
    if (n <= 0 || strcmp(line, "/private/tmp\n") || !in_directory("/")) return 7;
    puts("PASS working directory changes and spawn file actions");
    return 0;
}
