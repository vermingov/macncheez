# SPDX-License-Identifier: GPL-3.0-or-later
"""Build a Foundation category from the fork's pinned LGPL task implementation."""
from hashlib import sha256
from pathlib import Path

source = Path(__file__).resolve().parents[5] / "src/external/foundation/src/NSTask.m"
data = source.read_bytes()
if sha256(data).hexdigest() != "8fa1c3f4b9cf45b543b93495102899943e73a287f08ce64bb32dd9cfbcfae34c":
    raise SystemExit("Check out the pinned Darling Foundation submodule")
text = data.decode()


def section(start, end):
    offset = text.index(start)
    return text[offset:text.index(end, offset)]


# The guest kernel can report EBADF for EVFILT_PROC if a child exits before
# registration. Use the existing Foundation dedicated-thread model for the
# whole child lifetime. Only that thread reaps, including for fast exits.
print("// Adapted from darling-foundation/src/NSTask.m (LGPL 2.1)")
print(section("#import <Foundation/NSTask.h>", "#if __BLOCKS__\n#include <os/log.h>"))
print("""
#include <errno.h>
extern char ***_NSGetEnviron(void);
#define os_log_debug(...) ((void)0)
#define os_log_info(...) ((void)0)
""")
print(section("static NSString* const kArgs", "static os_log_t nstask_get_log"))
print(section("@interface NSConcreteTask", "@implementation NSConcreteTask"))
print("@implementation NSConcreteTask (ChildExit)")
launch = section("- (void)waitUntilExit", "// the monitor is used to actually monitor")
launch = launch.replace("dupStringArray(*_NSGetEnviron()", "dupStringArray((const char **)*_NSGetEnviron()")
launch = launch.replace("&attrs, cArgs, cEnv)", "&attrs, (char *const *)cArgs, (char *const *)cEnv)")
print(launch)
print("""
        [NSThread detachNewThreadSelector:@selector(mcWaitForChild:)
                                 toTarget:self withObject:nil];
        return YES;
    }
}

- (void)mcWaitForChild:(id)unused {
    @autoreleasepool {
        int status = 0;
        pid_t child;
        do {
            child = waitpid(_pid, &status, 0);
        } while (child == -1 && errno == EINTR);
        if (child != _pid) {
            NSLog(@"NSTask failed to wait for child (errno %d)", errno);
            return;
        }
""")
print(section("@synchronized(self) {\n\t\t\t\t_code = NSTaskStatusFromWaitStatus", "dispatch_source_cancel(_monitor);"))
print("""
        }
    }
}
@end
""")
