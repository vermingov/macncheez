// SPDX-License-Identifier: GPL-3.0-or-later
// Included only by the ARM64 typed bridge. The protocol objects are opaque:
// only a process-local token, never a native address, crosses the guest ABI.
#include <wayland-client-core.h>
#include <stddef.h>
#include <unistd.h>

#define WL_DISPLAY_INT(X) \
    X(wl_display_get_fd) X(wl_display_get_error) X(wl_display_flush) \
    X(wl_display_roundtrip) X(wl_display_dispatch_pending) \
    X(wl_display_prepare_read) X(wl_display_read_events)
#define WL_ENTRIES(X) \
    WL_DISPLAY_INT(X) X(wl_display_connect) X(wl_display_disconnect) \
    X(wl_display_cancel_read) X(wl_display_create_queue) \
    X(wl_display_roundtrip_queue) X(wl_event_queue_destroy) \
    X(wl_proxy_add_dispatcher) X(wl_proxy_get_user_data) \
    X(wl_proxy_marshal_array_flags) X(wl_proxy_destroy) X(wl_proxy_get_id) \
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
    enum { DISPLAY_HANDLE, QUEUE_HANDLE, WRAPPER_HANDLE, PROXY_HANDLE } kind;
    struct wl_handle *assigned_queue;
    uintptr_t token, dispatcher, implementation, data;
    const struct wl_interface *iface;
    unsigned users, children, version;
    union { struct wl_display *dpy; struct wl_event_queue *queue; struct wl_proxy *proxy; };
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

// Only use protocol metadata from installed host tables. Never dereference
// guest function tables, swap proxy addresses with the guest or forward
// unknown interfaces. The generic registry constructor carries its own type.
extern const struct wl_interface xdg_wm_base_interface;
extern const struct wl_interface xdg_surface_interface;
extern const struct wl_interface xdg_toplevel_interface;
#include <wayland-client-protocol.h>

static const struct wl_interface *wl_supported(const char *name)
{
    static const struct wl_interface *const types[] = {
        &wl_callback_interface, &wl_registry_interface, &wl_compositor_interface,
        &wl_seat_interface, &wl_keyboard_interface, &wl_pointer_interface,
        &wl_shm_interface, &wl_shm_pool_interface, &wl_buffer_interface,
        &wl_subcompositor_interface, &wl_subsurface_interface,
        &wl_output_interface, &wl_surface_interface, &wl_region_interface,
        &xdg_wm_base_interface, &xdg_surface_interface, &xdg_toplevel_interface
    };
    for (size_t i = 0; i < sizeof(types) / sizeof(types[0]); ++i)
        if (!strcmp(types[i]->name, name)) return types[i];
    return NULL;
}

static bool wl_global_supported(const struct wl_interface *iface)
{
    return iface == &wl_compositor_interface || iface == &wl_output_interface ||
           iface == &wl_shm_interface || iface == &wl_subcompositor_interface ||
           iface == &wl_seat_interface || iface == &xdg_wm_base_interface;
}

static int wl_marshal(struct emu_arm64_vm *vm, struct hostlib_symbol symbol,
    struct darling_emu_arm64_state *state, uintptr_t *fault)
{
    const uintptr_t token = state->x[0], descriptor = state->x[2], args = state->x[5];
    const uint32_t opcode = state->x[1], version = state->x[3], flags = state->x[4];
    state->x[0] = 0;
    const struct wl_interface *iface = NULL;
    struct wl_handle *child = NULL;
    if (descriptor) {
        uintptr_t name;
        char text[64];
        if (!emu_arm64_vm_read(vm, descriptor, &name, sizeof(name), false)) {
            *fault = descriptor;
            return -EFAULT;
        }
        if (emu_arm64_vm_read_string(vm, name, text, sizeof(text))) {
            *fault = name;
            return -EFAULT;
        }
        iface = wl_supported(text);
        if (!iface) {
            errno = ENOTSUP;
            return 0;
        }
        child = wl_reserve();
        if (!child) return 0;
    }

    int result = 0;
    pthread_mutex_lock(&lock);
    struct wl_handle *p = wl_find(token);
    if (!p || p->kind == QUEUE_HANDLE) goto invalid;
    const struct wl_interface *type = p->kind == PROXY_HANDLE ? p->iface : &wl_display_interface;
    if (opcode >= (uint32_t)type->method_count) goto invalid;
    const struct wl_message *method = &type->methods[opcode];
    const bool destroy = !strcmp(method->name, "destroy") || !strcmp(method->name, "release");
    if (flags != (destroy ? WL_MARSHAL_FLAG_DESTROY : 0) || (destroy && p->users)) goto invalid;
    const char *sig = method->signature;
    unsigned since = 0;
    while (*sig >= '0' && *sig <= '9') since = since * 10 + (*sig++ - '0');
    if (p->version && since > p->version) goto invalid;
    union wl_argument native[12] = {0};
    char string[4096];
    bool used_string = false, constructed = false;
    for (size_t i = 0; *sig; ++i) {
        if (i >= 12 || !args || args > UINTPTR_MAX - i * 8) goto invalid;
        bool optional = *sig == '?';
        if (optional) ++sig;
        uint64_t value;
        if (!emu_arm64_vm_read(vm, args + i * 8, &value, sizeof(value), false)) {
            *fault = args + i * 8;
            result = -EFAULT;
            goto invalid;
        }
        switch (*sig++) {
        case 'u': native[i].u = value; break;
        case 'i': native[i].i = value; break;
        case 'h': native[i].h = value; break;
        case 'f': native[i].f = value; break;
        case 's':
            if (!value && optional) break;
            if (used_string || !value) goto invalid;
            if (emu_arm64_vm_read_string(vm, value, string, sizeof(string))) {
                *fault = value;
                result = -EFAULT;
                goto invalid;
            }
            used_string = true;
            native[i].s = string;
            break;
        case 'n':
            if (!iface || constructed || value) goto invalid;
            if (type == &wl_registry_interface) {
                if (!used_string || strcmp(string, iface->name) || !version ||
                    version > (uint32_t)iface->version || version != native[2].u ||
                    !wl_global_supported(iface)) goto invalid;
            } else {
                // A fixed new_id inherits its creator's negotiated version.
                // For example, wl_surface.frame creates a version-1 interface
                // with the version of the surface, even on version 4 surfaces.
                if (method->types[i] != iface || version != p->version) goto invalid;
            }
            constructed = true;
            break;
        case 'o': {
            if (!value && optional) break;
            struct wl_handle *object = wl_find(value);
            if (!object || object->kind != PROXY_HANDLE || object->display != p->display ||
                object->iface != method->types[i]) goto invalid;
            native[i].o = (struct wl_object *)object->proxy;
            break;
        }
        default: goto invalid;
        }
    }
    if (constructed != (child != NULL)) goto invalid;
    // Array marshalling queues a request without dispatching callbacks. Hold
    // the table lock so every referenced object survives the complete send.
    struct wl_proxy *target = p->kind == DISPLAY_HANDLE ? (struct wl_proxy *)p->dpy : p->proxy;
    struct wl_proxy *created = HOST_FN(wl_proxy_marshal_array_flags)(target, opcode,
                                                         iface, version, flags, native);
    if (destroy) wl_forget(p);
    else if (created && child) {
        child->kind = PROXY_HANDLE;
        child->iface = iface;
        child->version = version;
        child->display = p->display ? p->display : p;
        child->assigned_queue = p->assigned_queue;
        if (child->assigned_queue) ++child->assigned_queue->children;
        child->proxy = created;
        state->x[0] = wl_publish(child);
        child = NULL;
    }
    goto out;
invalid:
    errno = EINVAL;
out:
    pthread_mutex_unlock(&lock);
    free(child);
    return result;
}

// Synchronous re-entry only during a call that can dispatch events. A guest
// listener can destroy its own proxy or start another roundtrip.
struct wl_frame {
    struct emu_arm64_vm *vm;
    const struct darling_emu_arm64_state *caller;
    emu_arm64_hostlib_callback invoke;
    bool failed;
};
static _Thread_local struct wl_frame *wl_active;

// ARM64 wl_message, argument slots and strings live below the guest red zone.
// Only copy scalar, string, proxy and array values for supported interfaces.
struct wl_guest_event {
    uint64_t name, signature, types;
    uint64_t args[12], no_objects[12], arrays[12][3];
    char event[64], format[24], payload[2048];
};

static int wl_deliver(const void *cookie, void *target, uint32_t opcode,
                      const struct wl_message *message, union wl_argument *args)
{
    struct wl_frame *frame = wl_active;
    // wl_keyboard.keymap is the only supported event carrying an fd. The
    // guest and the compositor client share a descriptor table. Until the
    // listener runs, the bridge owns this descriptor even for dropped events.
    int keymap = !strcmp(message->name, "keymap") && !strcmp(message->signature, "uhu") ? args[1].h : -1;
    if (!frame || frame->failed) {
        if (keymap >= 0) close(keymap);
        return -1;
    }
    const uintptr_t token = (uintptr_t)cookie;
    pthread_mutex_lock(&lock);
    struct wl_handle *p = wl_find(token);
    if (!p || p->kind != PROXY_HANDLE || p->proxy != target) {
        pthread_mutex_unlock(&lock);
        if (keymap >= 0) close(keymap);
        return 0;
    }
    // Publish only globals that this protocol bridge can bind.
    if (p->iface == &wl_registry_interface && !strcmp(message->name, "global") &&
        !wl_global_supported(wl_supported(args[1].s))) {
        pthread_mutex_unlock(&lock);
        return 0;
    }
    // Do not announce a device whose constructor is unavailable.
    const bool capabilities = p->iface == &wl_seat_interface && !strcmp(message->name, "capabilities");
    const uintptr_t entry = p->dispatcher;
    const uint64_t parameters[] = {p->implementation, token, opcode};
    pthread_mutex_unlock(&lock);

    struct wl_guest_event event = {0};
    struct darling_emu_arm64_state caller = *frame->caller;
    if (!frame->invoke || !entry || caller.sp < 256 + sizeof(event) ||
        strlen(message->name) >= sizeof(event.event) ||
        strlen(message->signature) >= sizeof(event.format)) goto failed;
    const uintptr_t address = (caller.sp - 128 - sizeof(event)) & ~(uintptr_t)15;
    event.name = address + offsetof(struct wl_guest_event, event);
    event.signature = address + offsetof(struct wl_guest_event, format);
    event.types = address + offsetof(struct wl_guest_event, no_objects);
    strcpy(event.event, message->name);
    strcpy(event.format, message->signature);
    const char *sig = event.format;
    size_t used = 0;
    while (*sig >= '0' && *sig <= '9') ++sig;
    for (size_t i = 0; *sig; ++i) {
        if (i >= 12) goto failed;
        if (*sig == '?') ++sig;
        uintptr_t data = address + offsetof(struct wl_guest_event, payload) + used;
        switch (*sig++) {
        case 'h':
            if (i != 1 || keymap < 0) goto failed;
            event.args[i] = keymap;
            break;
        case 'u': event.args[i] = args[i].u; break;
        case 'i': event.args[i] = (uint32_t)args[i].i; break;
        case 'f': event.args[i] = (uint32_t)args[i].f; break;
        case 'o':
            if (args[i].o) {
                pthread_mutex_lock(&lock);
                for (struct wl_handle *object = wl_handles; object; object = object->next)
                    if (object->kind == PROXY_HANDLE && object->proxy == (struct wl_proxy *)args[i].o) {
                        event.args[i] = object->token;
                        break;
                    }
                pthread_mutex_unlock(&lock);
            }
            break;
        case 's':
            if (args[i].s) {
                size_t len = strlen(args[i].s) + 1;
                if (len > sizeof(event.payload) - used) goto failed;
                memcpy(event.payload + used, args[i].s, len);
                event.args[i] = data;
                used += len;
            }
            break;
        case 'a': {
            const struct wl_array *array = args[i].a;
            if (!array || array->size > sizeof(event.payload) - used) goto failed;
            if (array->size) memcpy(event.payload + used, array->data, array->size);
            event.args[i] = address + offsetof(struct wl_guest_event, arrays) + i * 24;
            event.arrays[i][0] = array->size;
            event.arrays[i][2] = data;
            used += array->size;
            break;
        }
        default: goto failed;
        }
    }
    if (capabilities) event.args[0] &= WL_SEAT_CAPABILITY_KEYBOARD | WL_SEAT_CAPABILITY_POINTER;
    if (!emu_arm64_vm_write(frame->vm, address, &event, sizeof(event))) goto failed;
    // The hostlib callback copies caller state, replacing only x0 through x2.
    caller.sp = address;
    caller.x[3] = address;
    caller.x[4] = address + offsetof(struct wl_guest_event, args);
    uint64_t result;
    // The listener can close the fd and reuse its number before returning.
    keymap = -1;
    if (frame->invoke(&caller, entry, parameters, &result)) return (int32_t)result;
failed:
    if (keymap >= 0) close(keymap);
    frame->failed = true;
    return -1;
}

static int wl_set_dispatcher(struct hostlib_symbol symbol, struct darling_emu_arm64_state *state)
{
    pthread_mutex_lock(&lock);
    struct wl_handle *p = wl_find(state->x[0]);
    int result = -1;
    if (p && p->kind == PROXY_HANDLE && !p->dispatcher && state->x[1]) {
        result = HOST_FN(wl_proxy_add_dispatcher)(p->proxy, wl_deliver, (void *)p->token, NULL);
        if (!result) {
            p->dispatcher = state->x[1];
            p->implementation = state->x[2];
            p->data = state->x[3];
        }
    } else errno = EINVAL;
    pthread_mutex_unlock(&lock);
    state->x[0] = (uint32_t)result;
    return 0;
}

static int wl_dispatch_arm64(struct emu_arm64_vm *vm, struct hostlib_symbol symbol,
    struct darling_emu_arm64_state *state, uintptr_t *fault, emu_arm64_hostlib_callback callback)
{
    const enum wl_operation op = wl_operation_for(symbol.function->name);
    const uintptr_t first = state->x[0], second = state->x[1];
    if (op == CALL_wl_proxy_add_dispatcher) return wl_set_dispatcher(symbol, state);
    if (op == CALL_wl_proxy_get_user_data) {
        pthread_mutex_lock(&lock);
        struct wl_handle *p = wl_find(first);
        state->x[0] = p && p->kind == PROXY_HANDLE ? p->data : 0;
        pthread_mutex_unlock(&lock);
        return 0;
    }
    if (op == CALL_wl_proxy_marshal_array_flags)
        return wl_marshal(vm, symbol, state, fault);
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
    const bool release_proxy = op == CALL_wl_proxy_destroy;
    const bool property = op == CALL_wl_proxy_get_version || op == CALL_wl_proxy_get_id;
    const int kind = destroy ? QUEUE_HANDLE : release_proxy ? PROXY_HANDLE :
                     unwrapping ? WRAPPER_HANDLE : DISPLAY_HANDLE;
    if (!p || (property ? p->kind == QUEUE_HANDLE :
               setting_queue ? (p->users || (p->kind != WRAPPER_HANDLE && p->kind != PROXY_HANDLE)) :
               p->kind != kind) ||
        (queued && (!q || q->kind != QUEUE_HANDLE || q->display != (setting_queue ? p->display : p)))) {
        pthread_mutex_unlock(&lock);
        errno = EINVAL;
        state->x[0] = (wrapping || op == CALL_wl_display_create_queue) ? 0 : UINT32_MAX;
        return 0;
    }
    // Queue assignment on a raw display is invalid. The public Wayland API
    // provides create_wrapper so a private queue can be used without doing that.
    if (setting_queue) {
        HOST_FN(wl_proxy_set_queue)(p->proxy, q ? q->queue : NULL);
        if (p->assigned_queue) --p->assigned_queue->children;
        if (q) ++q->children;
        p->assigned_queue = q;
        pthread_mutex_unlock(&lock);
        return 0;
    }
    if (property) {
        struct wl_proxy *proxy = p->kind == DISPLAY_HANDLE ? (struct wl_proxy *)p->dpy : p->proxy;
        state->x[0] = op == CALL_wl_proxy_get_id ? HOST_FN(wl_proxy_get_id)(proxy)
                                                 : HOST_FN(wl_proxy_get_version)(proxy);
        pthread_mutex_unlock(&lock);
        return 0;
    }
    if (destroy || unwrapping || release_proxy || op == CALL_wl_display_disconnect) {
        if (p->users || p->children) {
            pthread_mutex_unlock(&lock);
            errno = EBUSY;
            return 0;
        }
        if (destroy) HOST_FN(wl_event_queue_destroy)(p->queue);
        else if (release_proxy) HOST_FN(wl_proxy_destroy)(p->proxy);
        else if (unwrapping) HOST_FN(wl_proxy_wrapper_destroy)(p->proxy);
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
    struct wl_frame frame = {vm, state, callback, false};
    struct wl_frame *parent = wl_active;
    wl_active = &frame;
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
            created->proxy = HOST_FN(wl_proxy_create_wrapper)(p->dpy);
            if (!created->proxy) { free(created); created = NULL; }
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
    wl_active = parent;
    if (frame.failed) {
        errno = EFAULT;
        result = -1;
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
