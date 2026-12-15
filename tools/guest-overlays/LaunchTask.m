// SPDX-License-Identifier: GPL-3.0-or-later
#import "TaskABI.h"
extern const void *const kSecGuestAttributePid;
extern const void *CFNumberCreate(const void *,long,const void *);
extern const void *CFDictionaryCreate(const void *,const void **,const void **,long,const void *,const void *);
extern const char kCFTypeDictionaryKeyCallBacks, kCFTypeDictionaryValueCallBacks;
extern const void *CFURLCreateFromFileSystemRepresentation(const void *,const unsigned char *,long,unsigned char);
extern void CFRelease(const void *);
extern int SecStaticCodeCreateWithPath(const void *,unsigned,SecStaticCodeRef *);
extern int SecCodeCopyGuestWithAttributes(SecCodeRef,const void *,unsigned,SecCodeRef *);
extern int *__error(void);

static char requirementKey, checkKey;
enum { retainNonatomic = 1, copyNonatomic = 3, denied = 13, interrupted = 4,
       terminateChild = 9, continueChild = 19 };

void setTaskCheck(NSTask *task, id requirement, DarlingIdentityCheck check) {
    @synchronized(task) {
        objc_setAssociatedObject(task, &requirementKey, requirement, retainNonatomic);
        objc_setAssociatedObject(task, &checkKey, check, copyNonatomic);
    }
}

id taskConstraint(NSTask *task) {
    @synchronized(task) {
        return objc_getAssociatedObject(task, &requirementKey);
    }
}

static bool checkPath(const char *path, DarlingIdentityCheck check) {
    if (!path || path[0] != '/') return false;
    const void *url = CFURLCreateFromFileSystemRepresentation(NULL, (const unsigned char *)path,
                                                             __builtin_strlen(path), false);
    if (!url) return false;
    SecStaticCodeRef code = NULL;
    int status = SecStaticCodeCreateWithPath(url, 0, &code);
    CFRelease(url);
    bool match = !status && code && check(code);
    if (code) CFRelease(code);
    return match;
}

// Validate the actual child using the same requirement. A path check alone
// cannot establish the identity of the image that the loader selected.
static bool checkChild(int pid, DarlingIdentityCheck check) {
    const void *number = CFNumberCreate(NULL, 3, &pid);
    if (!number) return false;
    const void *key = kSecGuestAttributePid;
    const void *attributes = CFDictionaryCreate(NULL, &key, &number, 1,
        &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFRelease(number);
    if (!attributes) return false;
    SecCodeRef child = NULL;
    int status = SecCodeCopyGuestWithAttributes(NULL, attributes, 0, &child);
    CFRelease(attributes);
    SecStaticCodeRef image = NULL;
    bool match = !status && child && !SecCodeCheckValidity(child, 0, NULL) &&
                 !SecCodeCopyStaticCode(child, 0, &image) && image && check(image);
    if (image) CFRelease(image);
    if (child) CFRelease(child);
    return match;
}

static int checkedSpawn(NSTask *task, int *pid, const char *path, void **actions,
                        void **attrs, const char **argv, const char **env) {
    DarlingIdentityCheck check = objc_getAssociatedObject(task, &checkKey);
    if (!check) {
        if (taskConstraint(task)) return denied;
        return posix_spawn(pid, path, actions, attrs, argv, env);
    }
    short flags = 0;
    if (!checkPath(path, check) || posix_spawnattr_getflags(attrs, &flags) ||
        posix_spawnattr_setflags(attrs, flags | POSIX_SPAWN_START_SUSPENDED))
        return denied;
    int child = 0;
    int status = posix_spawn(&child, path, actions, attrs, argv, env);
    if (status) return status;
    if (child <= 0) return denied;
    bool accepted = false;
    @try {
        if (checkChild(child, check) && kill(child, continueChild) == 0) {
            *pid = child;
            accepted = true;
        }
    } @finally {
        if (!accepted) {
            kill(child, terminateChild);
            int result;
            while (waitpid(child, &result, 0) < 0 && *__error() == interrupted) {}
        }
    }
    return accepted ? 0 : denied;
}

#include "DarlingTask.inc"
