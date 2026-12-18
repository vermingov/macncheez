// SPDX-License-Identifier: GPL-3.0-or-later
#include <mach/mach.h>
#include <os/lock.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <unistd.h>

static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
static _Atomic(mach_port_t) workerPort;
static int fds[2];
static int readOK;
static void *contend(void *pipeTest) {
    atomic_store(&workerPort, mach_thread_self());
    if (pipeTest) {
        char byte = 0;
        readOK = read(fds[0], &byte, 1) == 1 && byte == 'x';
        return NULL;
    }
    os_unfair_lock_lock(&lock);
    os_unfair_lock_unlock(&lock);
    return NULL;
}
static int exercise(int pipeTest) {
    pthread_t tid;
    os_unfair_lock_lock(&lock);
    atomic_store(&workerPort, MACH_PORT_NULL);
    if (pthread_create(&tid, NULL, contend, pipeTest ? fds : NULL)) return 1;
    mach_port_t thread;
    while (!(thread = atomic_load(&workerPort))) usleep(1000);
    usleep(50000);

    if (thread_suspend(thread) != KERN_SUCCESS) return 2;
    if (thread_resume(thread) != KERN_SUCCESS) return 3;
    os_unfair_lock_unlock(&lock);
    if (pipeTest && write(fds[1], "x", 1) != 1) return 5;
    if (pthread_join(tid, NULL)) return 4;
    mach_port_deallocate(mach_task_self(), thread);
    return 0;
}

int main(void) {
    if (pipe(fds)) return 1;
    if (exercise(0)) return 2;
    fprintf(stderr, "PASS suspend and resume lock waiter\n");
    if (exercise(1) || !readOK) return 3;
    close(fds[0]);
    close(fds[1]);
    fprintf(stderr, "PASS resume pipe read after suspension\n");
    return 0;
}
