// SPDX-License-Identifier: GPL-3.0-or-later
#include <mach/mach.h>
#include <stddef.h>
#include <stdio.h>

_Static_assert(TASK_BASIC_INFO == 18, "expected the Darwin arm64 flavor");
_Static_assert(TASK_BASIC_INFO_COUNT == 10, "basic info word count");
_Static_assert(offsetof(task_basic_info_data_t, resident_size) == 12, "resident size offset");

int main(void) {
    task_basic_info_data_t basic = {0};
    mach_msg_type_number_t n = TASK_BASIC_INFO_COUNT - 1;
    if (task_info(mach_task_self(), TASK_BASIC_INFO, (task_info_t)&basic, &n)
        != KERN_INVALID_ARGUMENT) return 1;

    n = TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_BASIC_INFO, (task_info_t)&basic, &n)
        != KERN_SUCCESS || n != TASK_BASIC_INFO_COUNT) return 2;
    if (!basic.resident_size || basic.resident_size > basic.virtual_size) return 3;

    mach_task_basic_info_data_t current = {0};
    n = MACH_TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&current, &n)
        != KERN_SUCCESS || n != MACH_TASK_BASIC_INFO_COUNT) return 4;
    if (!current.resident_size || current.resident_size > current.virtual_size) return 5;

    puts("PASS ARM64 task memory statistics, short buffer and current Mach flavor");
    return 0;
}
