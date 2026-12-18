// SPDX-License-Identifier: GPL-3.0-or-later
#include <pulse/context.h>
#include <pulse/mainloop.h>
#include <pulse/proplist.h>

#define PULSE_ENTRIES(X) \
    X(pa_proplist_new) X(pa_proplist_free) X(pa_proplist_sets) X(pa_proplist_gets) \
    X(pa_mainloop_new) X(pa_mainloop_get_api) X(pa_mainloop_free) \
    X(pa_context_new_with_proplist) X(pa_context_new) X(pa_context_get_state) X(pa_context_unref)

#define PULSE_ENUM(f) PULSE_##f,
enum pulse_operation { PULSE_INVALID, PULSE_ENTRIES(PULSE_ENUM) };
#undef PULSE_ENUM

static bool is_pulse(const struct emu_hl_library *lib)
{
    return !strcmp(lib->name, "pulse") && !strcmp(lib->soname, "libpulse.so.0");
}

static enum pulse_operation pulse_operation_for(const char *name)
{
#define PULSE_CASE(f) if (!strcmp(name, #f)) return PULSE_##f;
    PULSE_ENTRIES(PULSE_CASE)
#undef PULSE_CASE
    return PULSE_INVALID;
}

// Native handles are private to the loader. Never interpret a guest mainloop's
// callback table as a host vtable. Only a translated native loop supplies one.
enum pulse_kind { PULSE_LIST, PULSE_LOOP, PULSE_CONTEXT };
struct pulse_handle {
    struct pulse_handle *next;
    uintptr_t token;
    enum pulse_kind kind;
    void *object;
    pa_mainloop_api *api;
    struct pulse_handle *loop;
    unsigned users;
    void (*release_loop)(pa_mainloop *);
};
static struct pulse_handle *pulse_handles;
static uintptr_t pulse_serial;
static uintptr_t intern_string(struct emu_arm64_vm *vm, const char *text);

static struct pulse_handle *pulse_lookup(uintptr_t token, enum pulse_kind kind)
{
    if (!token) return NULL;
    for (struct pulse_handle *h = pulse_handles; h; h = h->next)
        if (h->token == token && h->kind == kind)
            return h;
    return NULL;
}

static void pulse_forget(struct pulse_handle *h)
{
    struct pulse_handle **p = &pulse_handles;
    while (*p != h) p = &(*p)->next;
    *p = h->next;
    free(h);
}

#define PULSE_FN(fn) ((__typeof__(&(fn)))symbol.target)
static int pulse_dispatch_arm64(struct emu_arm64_vm *vm, struct hostlib_symbol symbol,
    struct darling_emu_arm64_state *state, uintptr_t *fault)
{
    const enum pulse_operation op = pulse_operation_for(symbol.function->name);
    const uint64_t *x = state->x;
    char key[4096], value[4096];
    bool context = op == PULSE_pa_context_new || op == PULSE_pa_context_new_with_proplist;
    if (op == PULSE_pa_proplist_sets || op == PULSE_pa_proplist_gets || (context && x[1])) {
        if (emu_arm64_vm_read_string(vm, x[1], key, sizeof(key))) {
            *fault = x[1];
            return -EFAULT;
        }
    }
    if (op == PULSE_pa_proplist_sets && emu_arm64_vm_read_string(vm, x[2], value, sizeof(value))) {
        *fault = x[2];
        return -EFAULT;
    }
    uintptr_t result = 0;
    char *string = NULL;
    pthread_mutex_lock(&lock);
    struct pulse_handle *h = pulse_lookup(x[0], PULSE_LIST);
    if (op == PULSE_pa_proplist_new || op == PULSE_pa_mainloop_new || context) {
        struct pulse_handle *fresh = calloc(1, sizeof(*fresh));
        if (fresh && op == PULSE_pa_proplist_new) {
            fresh->kind = PULSE_LIST;
            fresh->object = PULSE_FN(pa_proplist_new)();
        } else if (fresh && op == PULSE_pa_mainloop_new) {
            fresh->kind = PULSE_LOOP;
            fresh->object = PULSE_FN(pa_mainloop_new)();
        } else if (fresh) {
            struct pulse_handle *loop = pulse_lookup(x[0] ^ 1, PULSE_LOOP);
            struct pulse_handle *props = pulse_lookup(x[2], PULSE_LIST);
            fresh->kind = PULSE_CONTEXT;
            if (loop && loop->api && !loop->release_loop) {
                if (op == PULSE_pa_context_new)
                    fresh->object = PULSE_FN(pa_context_new)(loop->api, x[1] ? key : NULL);
                else if (!x[2] || props)
                    fresh->object = PULSE_FN(pa_context_new_with_proplist)(loop->api,
                        x[1] ? key : NULL, props ? props->object : NULL);
                if (fresh->object) {
                    fresh->loop = loop;
                    ++loop->users;
                }
            }
        }
        if (fresh && fresh->object) {
            result = fresh->token = UINT64_C(0x5041000000000000) | (++pulse_serial << 1);
            fresh->next = pulse_handles;
            pulse_handles = fresh;
        } else {
            free(fresh);
        }
    } else if (op == PULSE_pa_proplist_free && h) {
        PULSE_FN(pa_proplist_free)(h->object);
        pulse_forget(h);
    } else if (op == PULSE_pa_proplist_sets) {
        result = h ? PULSE_FN(pa_proplist_sets)(h->object, key, value) : -1;
    } else if (op == PULSE_pa_proplist_gets && h) {
        const char *text = PULSE_FN(pa_proplist_gets)(h->object, key);
        if (text) string = strdup(text);
    } else if (op == PULSE_pa_mainloop_get_api || op == PULSE_pa_mainloop_free) {
        h = pulse_lookup(x[0], PULSE_LOOP);
        if (h && op == PULSE_pa_mainloop_get_api) {
            h->api = PULSE_FN(pa_mainloop_get_api)(h->object);
            if (h->api) result = h->token | 1;
        } else if (h && h->users) {
            // Context destruction can still access the loop. Retire both
            // guest tokens now, releasing the native loop on the last unref.
            h->release_loop = PULSE_FN(pa_mainloop_free);
            h->token = 0;
        } else if (h) {
            PULSE_FN(pa_mainloop_free)(h->object);
            pulse_forget(h);
        }
    } else if (op == PULSE_pa_context_get_state || op == PULSE_pa_context_unref) {
        h = pulse_lookup(x[0], PULSE_CONTEXT);
        if (op == PULSE_pa_context_get_state)
            result = h ? PULSE_FN(pa_context_get_state)(h->object) : PA_CONTEXT_FAILED;
        else if (h) {
            struct pulse_handle *loop = h->loop;
            PULSE_FN(pa_context_unref)(h->object);
            if (--loop->users == 0 && loop->release_loop) {
                loop->release_loop(loop->object);
                pulse_forget(loop);
            }
            pulse_forget(h);
        }
    }
    pthread_mutex_unlock(&lock);
    if (string) {
        result = intern_string(vm, string);
        free(string);
    }
    state->x[0] = result;
    return 0;
}
#undef PULSE_FN
#undef PULSE_ENTRIES
