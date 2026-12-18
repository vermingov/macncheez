// SPDX-License-Identifier: GPL-3.0-or-later
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>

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
    int fd = openat(dir, "data", O_CREAT | O_EXCL | O_RDWR, 0600);
    if (fd < 0 || linkat(dir, "data", dir, "backup", 0)) return 10;
    if (linkat(dir, "data", dir, "backup", 0) != -1 || errno != EEXIST) return 11;
    struct stat original, backup;
    if (fstat(fd, &original) || fstatat(dir, "backup", &backup, 0) ||
        original.st_ino != backup.st_ino || original.st_dev != backup.st_dev ||
        backup.st_nlink != 2) return 12;
    if (unlinkat(dir, "data", 0) || write(fd, "ok", 2) != 2 || close(fd)) return 13;
    fd = openat(dir, "backup", O_RDONLY);
    if (fd < 0 || read(fd, buffer, 2) != 2 || memcmp(buffer, "ok", 2) ||
        close(fd) || unlinkat(dir, "backup", 0)) return 14;
    puts("PASS hard link identity, EEXIST and writes after the original is removed");
    if (unlinkat(dir, "link", 0) || close(dir) || rmdir(path)) return 9;
    puts("PASS relative dangling symlink, directory descriptor and EEXIST");
    return 0;
}
