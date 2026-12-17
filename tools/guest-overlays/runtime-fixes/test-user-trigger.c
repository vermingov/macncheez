#include <sys/event.h>
#include <sys/time.h>
#include <errno.h>
#include <stdio.h>
#include <unistd.h>
#include <pthread.h>
#include <stdint.h>

static int q;
static void *post(void *arg) {
    usleep(30000);
    struct kevent change;
    EV_SET(&change, 7, EVFILT_USER, (unsigned short)(uintptr_t)arg, NOTE_TRIGGER, 0, NULL);
    return (void *)(intptr_t)kevent(q, &change, 1, NULL, 0, NULL);
}

int main(void) {
    q = kqueue();
    struct kevent change, event;
    EV_SET(&change, 7, EVFILT_USER, EV_ADD | EV_ENABLE | EV_CLEAR, 0, 0, NULL);
    if (q < 0 || kevent(q, &change, 1, NULL, 0, NULL)) return 1;
    for (int i = 0; i < 10; ++i) {
        pthread_t thread;
        unsigned short flags = i == 0 ? 0 : EV_CLEAR;
        if (pthread_create(&thread, NULL, post, (void *)(uintptr_t)flags)) return 2;
        struct timespec limit = { .tv_nsec = 500000000 };
        int n = kevent(q, NULL, 0, &event, 1, &limit);
        void *error = NULL;
        if (pthread_join(thread, &error) || error) return 3;
        if (n != 1 || event.filter != EVFILT_USER || event.ident != 7) {
            fprintf(stderr, "FAIL user event flags=%u returned=%d\n", flags, n);
            return 4;
        }
        struct timespec zero = {0};
        if (kevent(q, NULL, 0, &event, 1, &zero) != 0) return 5;
    }
    close(q);
    fprintf(stderr, "TEST user triggers delivered and cleared\n");
    return 0;
}
