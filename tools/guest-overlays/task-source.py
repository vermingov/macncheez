# SPDX-License-Identifier: GPL-3.0-or-later
"""Build a narrow overlay from the pinned LGPL Darling Foundation source."""
import hashlib
from pathlib import Path

source = Path(__file__).resolve().parents[2] / "src/external/foundation/src/NSTask.m"
data = source.read_bytes()
if hashlib.sha256(data).hexdigest() != "3bb2a4175feb40ca721d386fe1d6f97547b4bbef2d0379f102e3fc263843094a":
    raise SystemExit("Check out the pinned Darling Foundation before building")
text = data.decode()


def section(start, end):
    offset = text.index(start)
    return text[offset:text.index(end, offset)]


# Preserve Foundation's argument handling, file actions and wait semantics.
# Only the spawn site gains an optional constraint.
method = section("static void waiterCallback(", "- (BOOL)launchAndReturnError:")
assert method.count("posix_spawn(&_pid") == 1
print("// Generated from darling-foundation/src/NSTask.m (LGPL-2.1)")
print(section("static NSString* const kArgs", "static os_log_t nstask_get_log"))
print(section("#if __BLOCKS__\n// Where a task", "@implementation NSConcreteTask"))
print("@implementation NSConcreteTask (DarlingLaunchChecks)")
print(method.replace("posix_spawn(&_pid", "checkedSpawn(self, &_pid"))
print("@end")
