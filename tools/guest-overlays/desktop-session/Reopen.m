// SPDX-License-Identifier: GPL-3.0-or-later
// Use the pinned Darling LaunchServices delivery path without the
// launch-on-miss behaviour of open. A busy registry is not a request
// for a second instance.
#import "LSDeliver.h"
#include <string.h>

int main(int argc, char **argv) {
    if (argc != 2 || argv[1][0] != '/') return 2;
    CFURLRef bundle = CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)argv[1],
                                                             strlen(argv[1]), true);
    if (!bundle) return 2;
    pid_t pid = _LSFindRunningApplication(bundle);
    CFRelease(bundle);
    if (pid <= 0) return 3;
    return _LSDeliverReopenEvent(pid) == noErr ? 0 : 4;
}
