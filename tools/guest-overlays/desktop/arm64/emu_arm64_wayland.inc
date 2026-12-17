// SPDX-License-Identifier: GPL-3.0-or-later
// Included only by the ARM64 typed bridge. The protocol objects are opaque:
// only a process-local token, never a native address, crosses the guest ABI.
#include <wayland-client-core.h>

#define WL_DISPLAY_INT(X) \
    X(wl_display_get_fd) X(wl_display_get_error) X(wl_display_flush) \
    X(wl_display_roundtrip) X(wl_display_dispatch_pending) \
    X(wl_display_prepare_read) X(wl_display_read_events)
#define WL_ENTRIES(X) \
    WL_DISPLAY_INT(X) X(wl_display_connect) X(wl_display_disconnect) \
    X(wl_display_cancel_read) X(wl_display_create_queue) \
    X(wl_display_roundtrip_queue) X(wl_event_queue_destroy) \
    X(wl_proxy_set_queue) X(wl_proxy_get_version) X(wl_proxy_create_wrapper) X(wl_proxy_wrapper_destroy)

enum wl_operation {
    WL_INVALID,
#define WL_ENUM(name) CALL_##name,
    WL_ENTRIES(WL_ENUM)
#undef WL_ENUM
};

static enum wl_operation wl_operation_for(const char *name)
{
#define WL_CASE(fn) if (!strcmp(name, #fn)) return CALL_##fn;
    WL_ENTRIES(WL_CASE)
#undef WL_CASE
    return WL_INVALID;
}

static bool is_wayland(const struct emu_hl_library *library)
{
    return !strcmp(library->name, "wayland_client") &&
           !strcmp(library->soname, "libwayland-client.so.0");
}

// All list operations run under the hostlib lock. Pin handles during calls
// instead of holding the lock across blocking IPC or re-entering the guest.
struct wl_handle {
    struct wl_handle *next;
    struct wl_handle *display; // NULL for a connection, owner for children
    enum { DISPLAY_HANDLE, QUEUE_HANDLE, WRAPPER_HANDLE } kind;
    struct wl_handle *assigned_queue;
    uintptr_t token;
    unsigned users, children;
    union { struct wl_display *dpy; struct wl_event_queue *queue; struct wl_proxy *wrapper; };
};
static struct wl_handle *wl_handles;
static uintptr_t wl_generation = UINT64_C(0x600000000000);

static struct wl_handle *wl_find(uintptr_t token)
{
    for (struct wl_handle *p = wl_handles; p; p = p->next)
        if (p->token == token) return p;
    return NULL;
}

static struct wl_handle *wl_reserve(void)
{
    struct wl_handle *p = calloc(1, sizeof(*p));
    if (p) {
        pthread_mutex_lock(&lock);
        p->token = wl_generation;
        wl_generation += 16;
        pthread_mutex_unlock(&lock);
    }
    return p;
}

static uintptr_t wl_publish(struct wl_handle *p)
{
    p->next = wl_handles;
    wl_handles = p;
    if (p->display) ++p->display->children;
    return p->token;
}

static void wl_forget(struct wl_handle *victim)
{
    struct wl_handle **link = &wl_handles;
    while (*link != victim) link = &(*link)->next;
    *link = victim->next;
    if (victim->assigned_queue) --victim->assigned_queue->children;
    if (victim->display) --victim->display->children;
    free(victim);
}

#define HOST_FN(fn) ((__typeof__(&(fn)))symbol.target)

static int wl_dispatch_arm64(struct emu_arm64_vm *vm, struct hostlib_symbol symbol,
    struct darling_emu_arm64_state *state, uintptr_t *fault)
{
    const enum wl_operation op = wl_operation_for(symbol.function->name);
    const uintptr_t first = state->x[0], second = state->x[1];
    if (op == CALL_wl_display_connect) {
        char name[PATH_MAX];
        if (first && emu_arm64_vm_read_string(vm, first, name, sizeof(name))) {
            *fault = first;
            return -EFAULT;
        }
        struct wl_handle *p = wl_reserve();
        state->x[0] = 0;
        if (!p) return 0;
        p->dpy = HOST_FN(wl_display_connect)(first ? name : NULL);
        if (!p->dpy) { free(p); return 0; }
        pthread_mutex_lock(&lock);
        state->x[0] = wl_publish(p);
        pthread_mutex_unlock(&lock);
        return 0;
    }
    const bool destroy = op == CALL_wl_event_queue_destroy;
    const bool setting_queue = op == CALL_wl_proxy_set_queue;
    const bool unwrapping = op == CALL_wl_proxy_wrapper_destroy;
    const bool wrapping = op == CALL_wl_proxy_create_wrapper;
    const bool queued = op == CALL_wl_display_roundtrip_queue || (setting_queue && second);
    pthread_mutex_lock(&lock);
    struct wl_handle *p = wl_find(first);
    struct wl_handle *q = queued ? wl_find(second) : NULL;
    const int kind = destroy ? QUEUE_HANDLE : (unwrapping || setting_queue) ? WRAPPER_HANDLE : DISPLAY_HANDLE;
    if (!p || (p->kind != kind && !(op == CALL_wl_proxy_get_version && p->kind == WRAPPER_HANDLE)) ||
        (queued && (!q || q->kind != QUEUE_HANDLE || q->display != (setting_queue ? p->display : p)))) {
        pthread_mutex_unlock(&lock);
        errno = EINVAL;
        state->x[0] = (wrapping || op == CALL_wl_display_create_queue) ? 0 : UINT32_MAX;
        return 0;
    }
    // Queue assignment on a raw display is invalid. The public Wayland API
    // provides create_wrapper so a private queue can be used without doing that.
    if (setting_queue) {
        HOST_FN(wl_proxy_set_queue)(p->wrapper, q ? q->queue : NULL);
        if (p->assigned_queue) --p->assigned_queue->children;
        if (q) ++q->children;
        p->assigned_queue = q;
        pthread_mutex_unlock(&lock);
        return 0;
    }
    if (op == CALL_wl_proxy_get_version) {
        state->x[0] = HOST_FN(wl_proxy_get_version)(p->kind == WRAPPER_HANDLE ? p->wrapper : (struct wl_proxy *)p->dpy);
        pthread_mutex_unlock(&lock);
        return 0;
    }
    if (destroy || unwrapping || op == CALL_wl_display_disconnect) {
        if (p->users || p->children) {
            pthread_mutex_unlock(&lock);
            errno = EBUSY;
            return 0;
        }
        if (destroy) HOST_FN(wl_event_queue_destroy)(p->queue);
        else if (unwrapping) HOST_FN(wl_proxy_wrapper_destroy)(p->wrapper);
        else HOST_FN(wl_display_disconnect)(p->dpy);
        wl_forget(p);
        pthread_mutex_unlock(&lock);
        return 0;
    }
    ++p->users;
    if (q) ++q->users;
    pthread_mutex_unlock(&lock);
    struct wl_handle *created = NULL;
    int result = 0;
    switch (op) {
#define WL_EXEC(fn) case CALL_##fn: result = HOST_FN(fn)(p->dpy); break;
        WL_DISPLAY_INT(WL_EXEC)
#undef WL_EXEC
    case CALL_wl_display_cancel_read:
        HOST_FN(wl_display_cancel_read)(p->dpy);
        break;
    case CALL_wl_proxy_create_wrapper:
        created = wl_reserve();
        if (created) {
            created->display = p;
            created->kind = WRAPPER_HANDLE;
            created->wrapper = HOST_FN(wl_proxy_create_wrapper)(p->dpy);
            if (!created->wrapper) { free(created); created = NULL; }
        }
        break;
    case CALL_wl_display_create_queue:
        created = wl_reserve();
        if (created) {
            created->display = p;
            created->kind = QUEUE_HANDLE;
            created->queue = HOST_FN(wl_display_create_queue)(p->dpy);
            if (!created->queue) { free(created); created = NULL; }
        }
        break;
    case CALL_wl_display_roundtrip_queue:
        result = HOST_FN(wl_display_roundtrip_queue)(p->dpy, q->queue);
        break;
    default:
        errno = ENOSYS;
        result = -1;
        break;
    }
    pthread_mutex_lock(&lock);
    --p->users;
    if (q) --q->users;
    state->x[0] = created ? wl_publish(created) : (uint32_t)result;
    pthread_mutex_unlock(&lock);
    return 0;
}

#undef HOST_FN
#undef WL_ENTRIES
#undef WL_DISPLAY_INT
