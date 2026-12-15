// SPDX-License-Identifier: GPL-3.0-or-later
#import "Transport.h"
extern id makeParameters(id);
extern id makeOptions(bool);
extern bool checkCallbacks(void);
extern void *dispatch_queue_create(const char *, void *);
extern void dispatch_main(void);
extern id dispatch_data_create(const void *, size_t, void *, Block);
extern id dispatch_data_create_map(id, const void **, size_t *);
extern id nw_endpoint_create_host(const char *, const char *) PLUS_ONE;
extern id nw_connection_create(id, id) PLUS_ONE;
extern void nw_connection_set_state_changed_handler(id, void (^)(unsigned, id));
extern void nw_connection_set_queue(id, void *);
extern void nw_connection_start(id);
extern void nw_connection_cancel(id);
extern void nw_connection_send(id, id, id, bool, Completion);
extern void nw_connection_receive(id, unsigned, unsigned, void (^)(id, id, bool, id));
extern int nw_error_get_error_domain(id);
extern int nw_error_get_error_code(id);
extern void exit(int) __attribute__((noreturn));
extern int puts(const char *);
static void *queue;
static id peer, active;
static bool sent, received, failed;
extern void nw_protocol_stack_iterate_application_protocols(id, void (^)(id));
static int applicationsCount(id params) {
    __block int count = 0;
    nw_protocol_stack_iterate_application_protocols(params, ^(id option) { count++; });
    return count;
}
static void run(bool reject) {
    id params = makeParameters(makeOptions(reject));
    if (applicationsCount(params) != 1) exit(9);
    active = nw_connection_create(peer, params);
    nw_connection_set_queue(active, queue);
    nw_connection_set_state_changed_handler(active, ^(unsigned state, id error) {
        if (state == Ready) {
            if (reject) exit(10);
            nw_connection_receive(active, 8, 8, ^(id data, id context, bool complete, id error) {
                if (error || !data) exit(11);
                const void *p;
                size_t size;
                __attribute__((objc_precise_lifetime)) id mapped = dispatch_data_create_map(data, &p, &size);
                if (!mapped || size != 8 || __builtin_memcmp(p, "dataping", 8)) exit(12);
                received = 1;
                if (sent) nw_connection_cancel(active);
            });
        } else if (state == Failed) {
            if (!reject || nw_error_get_error_domain(error) != 1 || nw_error_get_error_code(error) != 22) exit(13);
            failed = 1;
            nw_connection_cancel(active);
        } else if (state == Cancelled) {
            if (!reject) { run(1); return; }
            if (!sent || !received || !failed || !checkCallbacks()) exit(14);
            puts("Swift framer TCP handshake, buffered input, output, wakeup, failure and cleanup passed");
            exit(0);
        }
    });
    nw_connection_start(active);
    if (!reject) {
        nw_connection_send(active, dispatch_data_create("ping", 4, 0, nil), nil, 1, ^(id error) {
            if (error) exit(15);
            sent = 1;
            if (received) nw_connection_cancel(active);
        });
    }
}
int main(int argc, char **argv) {
    if (argc != 2) return 2;
    @autoreleasepool {
        queue = dispatch_queue_create("guest.test", 0);
        peer = nw_endpoint_create_host("127.0.0.1", argv[1]);
        run(0);
        dispatch_main();
    }
}
