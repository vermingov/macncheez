// SPDX-License-Identifier: GPL-3.0-or-later
#include <CoreFoundation/CoreFoundation.h>
#include <fcntl.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define CHECK(test) do { if (!(test)) { fprintf(stderr, "failed line %d: %s\n", __LINE__, #test); return 1; } } while (0)

static int descriptors(void) {
    int count = 0;
    for (int i = 0; i < 256; ++i)
        if (fcntl(i, F_GETFD) != -1) ++count;
    return count;
}

static CFURLRef pathURL(const char *path) {
    return CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)path, strlen(path), false);
}

int main(void) {
    char dir[] = "/tmp/url-reference.XXXXXX";
    CHECK(mkdtemp(dir));
    char before[PATH_MAX], after[PATH_MAX];
    snprintf(before, sizeof(before), "%s/one space", dir);
    snprintf(after, sizeof(after), "%s/two", dir);
    int file = open(before, O_CREAT | O_EXCL | O_RDWR, 0600);
    CHECK(file >= 0);
    close(file);
    const char *names[] = {"/Applications", dir, before};
    for (unsigned i = 0; i < 3; ++i) {
        CFURLRef url = pathURL(names[i]);
        CHECK(url && CFURLResourceIsReachable(url, NULL));
        int initial = descriptors();
        for (int j = 0; j < 5; ++j) {
            CFURLRef ref = CFURLCreateFileReferenceURL(NULL, url, NULL);
            CHECK(ref && CFURLIsFileReferenceURL(ref));
            CFURLRef path = CFURLCreateFilePathURL(NULL, ref, NULL);
            CHECK(path && !CFURLIsFileReferenceURL(path));
            CHECK(CFURLHasDirectoryPath(path) == (i != 2));
            UInt8 bytes[PATH_MAX];
            CHECK(CFURLGetFileSystemRepresentation(path, true, bytes, sizeof(bytes)));
            struct stat a, b;
            CHECK(!stat((char *)bytes, &a) && !stat(names[i], &b));
            CHECK(a.st_dev == b.st_dev && a.st_ino == b.st_ino);
            CFRelease(path);
            CFRelease(ref);
        }
        CHECK(descriptors() == initial);
        CFRelease(url);
    }
    CFURLRef url = pathURL(before);
    CFURLRef ref = CFURLCreateFileReferenceURL(NULL, url, NULL);
    CHECK(ref && !rename(before, after));
    CFURLRef path = CFURLCreateFilePathURL(NULL, ref, NULL);
    CHECK(path && CFURLResourceIsReachable(path, NULL));
    CFRelease(path);
    CHECK(!unlink(after));
    file = open(after, O_CREAT | O_EXCL | O_RDWR, 0600);
    CHECK(file >= 0);
    close(file);
    CFErrorRef error = NULL;
    CHECK(!CFURLCreateFilePathURL(NULL, ref, &error) && error);
    CFRelease(error);
    CFRelease(ref);
    error = NULL;
    CHECK(!CFURLCreateFileReferenceURL(NULL, url, &error) && error);
    CFRelease(error);
    CFRelease(url);
    url = CFURLCreateWithString(NULL, CFSTR("https://example.invalid/"), NULL);
    error = NULL;
    CHECK(url && !CFURLCreateFileReferenceURL(NULL, url, &error) && error);
    CHECK(CFErrorGetCode(error) == 262);
    CFRelease(error);
    CFRelease(url);
    CHECK(!unlink(after) && !rmdir(dir));
    fprintf(stderr, "PASS file reference round trip, lifetime, rename and removal\n");
    return 0;
}
