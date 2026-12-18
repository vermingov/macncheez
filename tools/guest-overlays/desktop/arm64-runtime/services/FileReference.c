// SPDX-License-Identifier: GPL-3.0-or-later
// https://developer.apple.com/documentation/corefoundation/cfurlcreatefilereferenceurl(_:_:_:)
// Keep a guest descriptor for each live reference. F_GETPATH follows
// renames without scanning directories or exposing the host mount tree.
#include <CoreFoundation/CoreFoundation.h>
#include <CoreFoundation/CFURLPriv.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

struct reference {
    CFAllocatorRef parent;
    int fd;
};

static void finish(const void *info) {
    const struct reference *ref = info;
    close(ref->fd);
    CFRelease(ref->parent);
    free((void *)ref);
}
static void *allocate(CFIndex size, CFOptionFlags hint, void *info) {
    return CFAllocatorAllocate(((struct reference *)info)->parent, size, hint);
}
static void *resize(void *ptr, CFIndex size, CFOptionFlags hint, void *info) {
    return CFAllocatorReallocate(((struct reference *)info)->parent, ptr, size, hint);
}
static void dispose(void *ptr, void *info) {
    CFAllocatorDeallocate(((struct reference *)info)->parent, ptr);
}

static CFURLRef fail(CFErrorRef *error, CFIndex code) {
    if (error) *error = CFErrorCreate(NULL, kCFErrorDomainCocoa, code, NULL);
    return NULL;
}
static CFIndex readError(int err) {
    switch (err) {
    case ENOENT: case ENOTDIR: return kCFURLReadNoSuchResourceError;
    case EACCES: case EPERM: return kCFURLReadNoPermissionError;
    default: return kCFURLReadUnknownError;
    }
}

static CFURLRef originalPath(CFAllocatorRef alloc, CFURLRef url, CFErrorRef *error) {
    void *base = dlopen("/System/Library/Frameworks/CoreFoundation.framework/Versions/A/BaseCoreFoundation",
                        RTLD_LAZY | RTLD_NOLOAD | RTLD_FIRST);
    if (!base) return fail(error, kCFURLReadUnknownError);
    __typeof__(&CFURLCreateFilePathURL) convert = dlsym(base, "CFURLCreateFilePathURL");
    CFURLRef path = convert && convert != CFURLCreateFilePathURL ?
        convert(alloc, url, error) : fail(error, kCFURLReadUnknownError);
    dlclose(base);
    return path;
}

CFURLRef CFURLCreateFilePathURL(CFAllocatorRef alloc, CFURLRef url, CFErrorRef *error) {
    if (!CFURLIsFileReferenceURL(url)) return originalPath(alloc, url, error);
    CFAllocatorContext context = {0};
    CFAllocatorGetContext(CFGetAllocator(url), &context);
    if (context.release != finish) return fail(error, kCFURLReadNoSuchResourceError);
    struct reference *ref = context.info;
    struct stat held, current;
    char path[PATH_MAX];
    if (fstat(ref->fd, &held) || fcntl(ref->fd, F_GETPATH, path) < 0 || stat(path, &current))
        return fail(error, readError(errno));
    if (!held.st_nlink || held.st_dev != current.st_dev || held.st_ino != current.st_ino)
        return fail(error, kCFURLReadNoSuchResourceError);
    CFURLRef result = CFURLCreateFromFileSystemRepresentation(alloc, (const UInt8 *)path,
                                                              strlen(path), S_ISDIR(held.st_mode));
    return result ? result : fail(error, kCFURLReadInvalidResourceNameError);
}

CFURLRef CFURLCreateFileReferenceURL(CFAllocatorRef alloc, CFURLRef url, CFErrorRef *error) {
    CFURLRef path = CFURLCreateFilePathURL(alloc, url, error);
    if (!path) return NULL;
    UInt8 name[PATH_MAX];
    Boolean ok = CFURLGetFileSystemRepresentation(path, true, name, sizeof(name));
    CFRelease(path);
    if (!ok) return fail(error, kCFURLReadInvalidResourceNameError);
    struct stat st;
    if (stat((char *)name, &st)) return fail(error, readError(errno));
    if (!S_ISREG(st.st_mode) && !S_ISDIR(st.st_mode)) return fail(error, kCFURLReadUnknownError);
    int fd = open((char *)name, O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOCTTY);
    if (fd < 0) return fail(error, readError(errno));
    struct stat held;
    if (fstat(fd, &held) || held.st_dev != st.st_dev || held.st_ino != st.st_ino) {
        close(fd);
        return fail(error, kCFURLReadNoSuchResourceError);
    }
    // Associate the descriptor lifetime with the CF object. Forward
    // allocations to the requested parent, including the default case.
    struct reference *ref = malloc(sizeof(*ref));
    if (!ref) {
        close(fd);
        return fail(error, kCFURLReadUnknownError);
    }
    ref->fd = fd;
    ref->parent = CFRetain(alloc ? alloc : CFAllocatorGetDefault());
    CFAllocatorContext context = { .info = ref, .release = finish, .allocate = allocate,
        .reallocate = resize, .deallocate = dispose };
    CFAllocatorRef owner = CFAllocatorCreate(NULL, &context);
    if (!owner) {
        finish(ref);
        return fail(error, kCFURLReadUnknownError);
    }
    CFStringRef token = CFStringCreateWithFormat(NULL, NULL, CFSTR("/.file/id=%u.%llu"),
        (unsigned)held.st_dev, (unsigned long long)held.st_ino);
    CFURLRef result = token ? CFURLCreateWithFileSystemPath(owner, token, kCFURLPOSIXPathStyle,
                                                          S_ISDIR(held.st_mode)) : NULL;
    if (token) CFRelease(token);
    CFRelease(owner);
    return result ? result : fail(error, kCFURLReadUnknownError);
}
