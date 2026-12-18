// SPDX-License-Identifier: GPL-3.0-or-later
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(int argc, char **argv) {
    if (argc != 4 || strcmp(argv[1], "first") || strcmp(argv[2], "") ||
        strcmp(argv[3], "last") || argv[argc]) return 1;
    // Process-title setters use the original contiguous, writable argv range.
    for (int i = 1; i < argc; ++i)
        if (argv[i - 1] + strlen(argv[i - 1]) + 1 != argv[i]) return 2;
    char *end = argv[argc - 1] + strlen(argv[argc - 1]) + 1;
    memset(argv[0], 0, (size_t)(end - argv[0]));
    if (argv[3][0]) return 3;
    puts("PASS ordered writable argv including an empty argument");

    char path[] = "/tmp/macncheez-links.XXXXXX";
    if (!mkdtemp(path)) return 4;
    int dir = open(path, O_RDONLY | O_DIRECTORY);
    if (dir < 0) return 5;
    char buffer[32];
    const char target[] = "../missing";
    if (symlinkat(target, dir, "link")) return 6;
    if (symlinkat("other", dir, "link") != -1 || errno != EEXIST) return 7;
    if (readlinkat(dir, "link", buffer, sizeof(buffer)) != sizeof(target) - 1 ||
        memcmp(buffer, target, sizeof(target) - 1)) return 8;
    if (unlinkat(dir, "link", 0) || close(dir) || rmdir(path)) return 9;
    puts("PASS relative dangling symlink, directory descriptor and EEXIST");
    return 0;
}
