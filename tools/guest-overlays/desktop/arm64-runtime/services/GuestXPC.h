// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../../../FoundationABI.h"
#pragma clang assume_nonnull begin
@protocol OS_xpc_object @end
typedef id<OS_xpc_object> xpc_object_t;
int objc_sync_enter(id);
int objc_sync_exit(id);
@interface OS_dispatch_queue : NSObject @end
typedef OS_dispatch_queue *dispatch_queue_t;
typedef const struct _xpc_type_s *xpc_type_t;
typedef long long mc_i64;
typedef unsigned long long mc_u64;
typedef void (^mc_handler)(xpc_object_t);
#define MC_CREATE __attribute__((ns_returns_retained))
xpc_type_t xpc_get_type(xpc_object_t);
#define MC_TYPE(name, token) \
    extern const struct _xpc_type_s _xpc_type_##name; \
    static inline xpc_type_t _swift_xpc_type_##token(void) { return &_xpc_type_##name; }
MC_TYPE(array, ARRAY)
MC_TYPE(dictionary, DICTIONARY)
MC_TYPE(bool, BOOL)
MC_TYPE(string, STRING)
MC_TYPE(int64, INT64)
MC_TYPE(uint64, UINT64)
MC_TYPE(error, ERROR)
MC_TYPE(connection, CONNECTION)
extern const unsigned char _xpc_error_connection_interrupted;
static inline _Bool mcInterrupted(xpc_object_t event) {
    return (__bridge const void *)event == &_xpc_error_connection_interrupted;
}
extern const char *const _xpc_error_key_description;
xpc_object_t _Nullable xpc_dictionary_create(const void *_Nullable, const void *_Nullable, unsigned long) MC_CREATE;
xpc_object_t _Nullable xpc_dictionary_create_reply(xpc_object_t) MC_CREATE;
_Bool xpc_dictionary_expects_reply(xpc_object_t);
long xpc_dictionary_get_count(xpc_object_t);
xpc_object_t _Nullable xpc_dictionary_get_value(xpc_object_t, const char *);
void xpc_dictionary_set_value(xpc_object_t, const char *, xpc_object_t _Nullable);
void xpc_dictionary_set_string(xpc_object_t, const char *, const char *);
const char *_Nullable xpc_dictionary_get_string(xpc_object_t, const char *);
const void *_Nullable xpc_dictionary_get_data(xpc_object_t, const char *, long *);
void xpc_dictionary_set_data(xpc_object_t, const char *, const void *, long);
void xpc_dictionary_set_int64(xpc_object_t, const char *, mc_i64);
void xpc_dictionary_set_uint64(xpc_object_t, const char *, mc_u64);
void xpc_dictionary_set_bool(xpc_object_t, const char *, _Bool);
_Bool xpc_dictionary_get_bool(xpc_object_t, const char *);
_Bool xpc_bool_get_value(xpc_object_t);
const char *_Nullable xpc_string_get_string_ptr(xpc_object_t);
mc_i64 xpc_int64_get_value(xpc_object_t);
mc_u64 xpc_uint64_get_value(xpc_object_t);
xpc_object_t _Nullable xpc_array_create(const void *_Nullable, unsigned long) MC_CREATE;
long xpc_array_get_count(xpc_object_t);
void xpc_array_append_value(xpc_object_t, xpc_object_t);
xpc_object_t _Nullable xpc_copy(xpc_object_t) MC_CREATE;
xpc_object_t _Nullable xpc_connection_create(const char *_Nullable, dispatch_queue_t _Nullable) MC_CREATE;
xpc_object_t _Nullable xpc_connection_create_mach_service(const char *, dispatch_queue_t _Nullable, mc_u64) MC_CREATE;
void xpc_connection_set_context(xpc_object_t, void *);
void xpc_connection_set_finalizer_f(xpc_object_t, void (*)(void *));
char *_Nullable strdup(const char *);
void free(void *_Nullable);

// The guest libxpc stores a borrowed pointer to its service name. Swift's
// temporary UTF-8 conversion expires before an inactive connection resumes.
// Keep the copy with the connection through its last asynchronous callback.
static inline xpc_object_t _Nullable mcService(const char *service, dispatch_queue_t _Nullable queue,
                                              _Bool mach, mc_u64 flags) {
    char *name = strdup(service);
    if (!name) return (xpc_object_t)0;
    xpc_object_t connection = mach ? xpc_connection_create_mach_service(name, queue, flags)
                                   : xpc_connection_create(name, queue);
    if (!connection) {
        free(name);
        return (xpc_object_t)0;
    }
    xpc_connection_set_context(connection, name);
    xpc_connection_set_finalizer_f(connection, free);
    return connection;
}
void xpc_connection_set_event_handler(xpc_object_t, mc_handler);
void xpc_connection_resume(xpc_object_t);
void xpc_connection_cancel(xpc_object_t);
void xpc_connection_send_message(xpc_object_t, xpc_object_t);
void xpc_connection_send_message_with_reply(xpc_object_t, xpc_object_t, dispatch_queue_t, mc_handler);
xpc_object_t xpc_connection_send_message_with_reply_sync(xpc_object_t, xpc_object_t) MC_CREATE;
dispatch_queue_t dispatch_get_global_queue(long, unsigned long);
#pragma clang assume_nonnull end
