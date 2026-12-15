// SPDX-License-Identifier: GPL-3.0-or-later
static _Atomic(unsigned) startedTasks;
static _Atomic(unsigned) cancelledTasks;
void markTask(unsigned id, _Bool cancelled) {
    __c11_atomic_fetch_or(cancelled ? &cancelledTasks : &startedTasks, 1u << id, __ATOMIC_SEQ_CST);
}
unsigned tasksSeen(_Bool cancelled) {
    return __c11_atomic_load(cancelled ? &cancelledTasks : &startedTasks, __ATOMIC_SEQ_CST);
}
