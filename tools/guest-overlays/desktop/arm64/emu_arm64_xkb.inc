// SPDX-License-Identifier: GPL-3.0-or-later
#include <xkbcommon/xkbcommon.h>

#define XKB_ENTRIES(X) \
    X(xkb_context_new) X(xkb_context_unref) X(xkb_keymap_new_from_buffer) \
    X(xkb_keymap_new_from_names) X(xkb_keymap_layout_get_name) \
    X(xkb_keymap_unref) X(xkb_keymap_key_repeats) X(xkb_keymap_key_get_syms_by_level) \
    X(xkb_keymap_mod_get_index) X(xkb_state_new) X(xkb_state_unref) \
    X(xkb_state_update_mask) X(xkb_state_key_get_one_sym) X(xkb_state_key_get_utf8) \
    X(xkb_state_key_get_layout) X(xkb_state_mod_name_is_active) X(xkb_state_serialize_layout) \
    X(xkb_keysym_to_utf32) X(xkb_keysym_get_name)
enum xkb_operation {
    KEY_INVALID,
#define KEY_ENUM(name) KEY_##name,
    XKB_ENTRIES(KEY_ENUM)
#undef KEY_ENUM
};

static bool is_xkb(const struct emu_hl_library *lib)
{
    return !strcmp(lib->name, "xkbcommon") && !strcmp(lib->soname, "libxkbcommon.so.0");
}

static enum xkb_operation xkb_operation_for(const char *name)
{
#define KEY_CASE(fn) if (!strcmp(name, #fn)) return KEY_##fn;
    XKB_ENTRIES(KEY_CASE)
#undef KEY_CASE
    return KEY_INVALID;
}

// Native xkb handles never escape into guest storage. Borrowed keysym arrays
// have read-only guest mirrors whose lifetime follows the keymap.
struct key_array {
    struct key_array *next;
    uintptr_t address;
    size_t size;
    uint64_t owner;
    uint32_t key, layout, level;
};
enum key_type { KEY_CONTEXT, KEY_MAP, KEY_STATE };
struct key_object {
    struct key_object *next;
    enum key_type type;
    uintptr_t token;
    void *native;
    struct key_array *arrays;
};
static struct key_object *key_objects;
static uintptr_t key_generation = UINT64_C(0x610000000000);

static void key_release(struct emu_arm64_vm *vm, struct key_object **link)
{
    struct key_object *obj = *link;
    *link = obj->next;
    while (obj->arrays) {
        struct key_array *array = obj->arrays;
        obj->arrays = array->next;
        emu_arm64_vm_unmap_owned(vm, array->address, array->size, array->owner);
        free(array);
    }
    free(obj);
}

#define KEY_FN(fn) ((__typeof__(&(fn)))symbol.target)
static int key_symbols(struct emu_arm64_vm *vm, struct hostlib_symbol symbol,
                       struct key_object *obj, const uint64_t *x, uintptr_t *fault)
{
    const xkb_keysym_t *symbols = NULL;
    int count = KEY_FN(xkb_keymap_key_get_syms_by_level)(obj->native, x[1], x[2], x[3], &symbols);
    uintptr_t output = 0;
    if (count > 0) {
        struct key_array *a = obj->arrays;
        while (a && !(a->key == (uint32_t)x[1] && a->layout == (uint32_t)x[2] &&
                      a->level == (uint32_t)x[3])) a = a->next;
        if (!a) {
            a = calloc(1, sizeof(*a));
            if (!a) return 0;
            a->size = (size_t)count * sizeof(*symbols);
            long address = emu_arm64_vm_map_owned(vm, a->size, symbols, PROT_READ, &a->owner);
            if (address < 0) { free(a); return 0; }
            a->address = address;
            a->key = x[1];
            a->layout = x[2];
            a->level = x[3];
            a->next = obj->arrays;
            obj->arrays = a;
        }
        if (!emu_arm64_vm_owns(vm, a->address, a->size, a->owner)) return 0;
        output = a->address;
    }
    if (!emu_arm64_vm_write(vm, x[4], &output, sizeof(output))) {
        *fault = x[4];
        return -EFAULT;
    }
    return count;
}

static uintptr_t intern_string(struct emu_arm64_vm *vm, const char *text);

static int xkb_dispatch_arm64(struct emu_arm64_vm *vm, struct hostlib_symbol symbol,
    struct darling_emu_arm64_state *state, uintptr_t *fault)
{
    const enum xkb_operation op = xkb_operation_for(symbol.function->name);
    const uint64_t *x = state->x;
    if (op == KEY_xkb_keysym_to_utf32) {
        state->x[0] = KEY_FN(xkb_keysym_to_utf32)(x[0]);
        return 0;
    }
    if (op == KEY_xkb_keysym_get_name) {
        char buffer[256] = {0};
        size_t n = x[2] < sizeof(buffer) ? x[2] : sizeof(buffer);
        int length = KEY_FN(xkb_keysym_get_name)(x[0], buffer, n);
        if (n && !emu_arm64_vm_write(vm, x[1], buffer, strnlen(buffer, n - 1) + 1)) {
            *fault = x[1];
            return -EFAULT;
        }
        state->x[0] = (uint32_t)length;
        return 0;
    }
    const bool by_name = op == KEY_xkb_keymap_new_from_names;
    const bool create = by_name || op == KEY_xkb_context_new || op == KEY_xkb_keymap_new_from_buffer ||
                        op == KEY_xkb_state_new;
    const enum key_type type = op <= KEY_xkb_context_unref ? KEY_CONTEXT :
                               op <= KEY_xkb_keymap_mod_get_index ? KEY_MAP : KEY_STATE;
    enum key_type input = type;
    if (by_name || op == KEY_xkb_keymap_new_from_buffer) input = KEY_CONTEXT;
    if (op == KEY_xkb_state_new) input = KEY_MAP;
    uint64_t result = 0;
    int error = 0;
    char name[256], fields[5][512];
    struct xkb_rule_names rules = {0};
    if (by_name && x[1]) {
        uint64_t pointers[5];
        const char **parts[] = {&rules.rules, &rules.model, &rules.layout, &rules.variant, &rules.options};
        if (!emu_arm64_vm_read(vm, x[1], pointers, sizeof(pointers), false)) {
            *fault = x[1];
            return -EFAULT;
        }
        for (int i = 0; i < 5; ++i) {
            if (!pointers[i]) continue;
            if (emu_arm64_vm_read_string(vm, pointers[i], fields[i], sizeof(fields[i]))) {
                *fault = pointers[i];
                return -EFAULT;
            }
            *parts[i] = fields[i];
        }
    }
    char *bytes = NULL;
    if (op == KEY_xkb_keymap_mod_get_index || op == KEY_xkb_state_mod_name_is_active) {
        if (emu_arm64_vm_read_string(vm, x[1], name, sizeof(name))) {
            *fault = x[1];
            return -EFAULT;
        }
    }
    if (op == KEY_xkb_keymap_new_from_buffer) {
        if (!x[2] || x[2] > 16 * 1024 * 1024 || !(bytes = malloc(x[2]))) {
            state->x[0] = 0;
            return 0;
        }
        if (!emu_arm64_vm_read(vm, x[1], bytes, x[2], false)) {
            free(bytes);
            *fault = x[1];
            return -EFAULT;
        }
    }
    pthread_mutex_lock(&lock);
    struct key_object **link = &key_objects;
    while (*link && (*link)->token != x[0]) link = &(*link)->next;
    struct key_object *obj = *link;
    if (op != KEY_xkb_context_new && (!obj || obj->type != input)) {
        errno = EINVAL;
        goto out;
    }
    void *handle = obj ? obj->native : NULL;
    struct key_object *child = create ? calloc(1, sizeof(*child)) : NULL;
    if (create && !child) goto out;
    switch (op) {
    case KEY_xkb_context_new:
        child->native = KEY_FN(xkb_context_new)(x[0]);
        break;
    case KEY_xkb_keymap_new_from_names:
        child->native = KEY_FN(xkb_keymap_new_from_names)(handle, x[1] ? &rules : NULL, x[2]);
        break;
    case KEY_xkb_keymap_layout_get_name: {
        const char *label = KEY_FN(xkb_keymap_layout_get_name)(handle, x[1]);
        char *copy = label ? strdup(label) : NULL;
        pthread_mutex_unlock(&lock);
        state->x[0] = intern_string(vm, copy);
        free(copy);
        return 0;
    }
    case KEY_xkb_keymap_new_from_buffer:
        child->native = KEY_FN(xkb_keymap_new_from_buffer)(handle, bytes, x[2], x[3], x[4]);
        break;
    case KEY_xkb_state_new:
        child->native = KEY_FN(xkb_state_new)(handle);
        break;
    case KEY_xkb_context_unref:
        KEY_FN(xkb_context_unref)(handle);
        key_release(vm, link);
        break;
    case KEY_xkb_keymap_unref:
        KEY_FN(xkb_keymap_unref)(handle);
        key_release(vm, link);
        break;
    case KEY_xkb_state_unref:
        KEY_FN(xkb_state_unref)(handle);
        key_release(vm, link);
        break;
    case KEY_xkb_keymap_key_repeats:
        result = KEY_FN(xkb_keymap_key_repeats)(handle, x[1]);
        break;
    case KEY_xkb_keymap_mod_get_index:
        result = KEY_FN(xkb_keymap_mod_get_index)(handle, name);
        break;
    case KEY_xkb_keymap_key_get_syms_by_level: {
        int count = key_symbols(vm, symbol, obj, x, fault);
        if (count < 0) error = count;
        else result = count;
        break;
    }
    case KEY_xkb_state_key_get_one_sym:
        result = KEY_FN(xkb_state_key_get_one_sym)(handle, x[1]);
        break;
    case KEY_xkb_state_key_get_layout:
        result = KEY_FN(xkb_state_key_get_layout)(handle, x[1]);
        break;
    case KEY_xkb_state_serialize_layout:
        result = KEY_FN(xkb_state_serialize_layout)(handle, x[1]);
        break;
    case KEY_xkb_state_update_mask:
        result = KEY_FN(xkb_state_update_mask)(handle, x[1], x[2], x[3], x[4], x[5], x[6]);
        break;
    case KEY_xkb_state_mod_name_is_active:
        result = (uint32_t)KEY_FN(xkb_state_mod_name_is_active)(handle, name, x[2]);
        break;
    case KEY_xkb_state_key_get_utf8: {
        const size_t size = x[3] < 65536 ? x[3] : 65536;
        if (size && !(bytes = calloc(1, size))) break;
        int n = KEY_FN(xkb_state_key_get_utf8)(handle, x[1], bytes, size);
        if (size && !emu_arm64_vm_write(vm, x[2], bytes, strnlen(bytes, size - 1) + 1)) {
            *fault = x[2];
            error = -EFAULT;
        }
        result = (uint32_t)n;
        break;
    }
    default:
        error = -ENOSYS;
        break;
    }
    if (child && child->native) {
        child->type = type;
        child->token = key_generation;
        key_generation += 16;
        child->next = key_objects;
        key_objects = child;
        result = child->token;
    } else free(child);
out:
    pthread_mutex_unlock(&lock);
    free(bytes);
    state->x[0] = result;
    return error;
}
#undef XKB_ENTRIES
#undef KEY_FN
