// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#include <dispatch/dispatch.h>
#include <FSEvents/FSEvents.h>
#include <unistd.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static dispatch_semaphore_t seen;
static void changed(ConstFSEventStreamRef stream, void *client, size_t count, void *paths,
                    const FSEventStreamEventFlags *flags, const FSEventStreamEventId *events) {
    for (size_t i = 0; i < count; ++i) {
        const char *path = ((const char **)paths)[i];
        const char *base = strrchr(path, '/');
        if (base && !strcmp(base, "/example.txt"))
            dispatch_semaphore_signal(seen);
    }
}

int main(void) {
    @autoreleasepool {
        char dir[] = "/tmp/mc-stream.XXXXXX";
        if (!mkdtemp(dir))
            return 1;
        NSString *root = [NSString stringWithUTF8String:dir];
        NSString *file = [root stringByAppendingPathComponent:@"example.txt"];
        seen = dispatch_semaphore_create(0);
        FSEventStreamContext context = {0};
        FSEventStreamRef stream =
            FSEventStreamCreate(NULL, changed, &context, (__bridge CFArrayRef) @[ root ],
                                kFSEventStreamEventIdSinceNow, 0.05, kFSEventStreamCreateFlagFileEvents);
        if (!stream)
            return 2;
        FSEventStreamSetDispatchQueue(stream, dispatch_get_global_queue(0, 0));
        if (!FSEventStreamStart(stream))
            return 3;
        int fd = open(file.fileSystemRepresentation, O_CREAT | O_WRONLY, 0600);
        if (fd < 0)
            return 4;
        close(fd);
        long timeout = dispatch_semaphore_wait(seen, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC));
        FSEventStreamStop(stream);
        FSEventStreamInvalidate(stream);
        FSEventStreamRelease(stream);
        unlink(file.fileSystemRepresentation);
        rmdir(dir);
        if (timeout)
            return 5;
        fprintf(stderr, "PASS file creation delivered by guest FSEvents\n");
    }
    return 0;
}
