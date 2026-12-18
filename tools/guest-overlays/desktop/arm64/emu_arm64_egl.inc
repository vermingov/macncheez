// SPDX-License-Identifier: GPL-3.0-or-later
// EGL for translated offscreen CGL clients. Only process-local opaque tokens
// and copied arrays cross the guest boundary. EGL never sees guest pointers.
#define EGL_NO_X11
#include <EGL/egl.h>
#include <EGL/eglext.h>

enum egl_kind { EGL_DPY, EGL_CFG, EGL_CTX, EGL_SURF };
struct egl_object {
    struct egl_object *next;
    enum egl_kind kind;
    uintptr_t token;
    void *owner, *object;
};
static struct egl_object *egl_objects;
static uintptr_t egl_generation = UINT64_C(0x630000000000);
static _Thread_local EGLint egl_error;

// Serialize the handle table only. Never hold the translator lock in Mesa.
static uintptr_t egl_handle(enum egl_kind kind, void *owner, void *object)
{
    if (!object) return 0;
    pthread_mutex_lock(&lock);
    struct egl_object *p = egl_objects;
    for (; p; p = p->next)
        if (p->kind == kind && p->owner == owner && p->object == object) break;
    if (!p && (p = calloc(1, sizeof(*p)))) {
        *p = (struct egl_object){egl_objects, kind, ++egl_generation, owner, object};
        egl_objects = p;
    }
    uintptr_t token = p ? p->token : 0;
    pthread_mutex_unlock(&lock);
    if (!token) egl_error = EGL_BAD_ALLOC;
    return token;
}

static void *egl_native(enum egl_kind kind, void *owner, uintptr_t token)
{
    void *object = NULL;
    pthread_mutex_lock(&lock);
    for (struct egl_object *p = egl_objects; p; p = p->next)
        if (p->kind == kind && p->owner == owner && p->token == token) {
            object = p->object;
            break;
        }
    pthread_mutex_unlock(&lock);
    return object;
}

static void egl_forget(void *owner, uintptr_t token)
{
    pthread_mutex_lock(&lock);
    struct egl_object **link = &egl_objects;
    while (*link) {
        struct egl_object *p = *link;
        if ((token && p->token == token) || (!token && p->owner == owner)) {
            *link = p->next;
            free(p);
        } else link = &p->next;
    }
    pthread_mutex_unlock(&lock);
}

#define EGL_GUEST_ENTRIES(X) \
    X(eglGetDisplay) X(eglGetPlatformDisplay) X(eglInitialize) X(eglTerminate) \
    X(eglGetError) X(eglBindAPI) X(eglQueryAPI) X(eglQueryString) \
    X(eglGetConfigs) X(eglChooseConfig) X(eglGetConfigAttrib) \
    X(eglCreatePbufferSurface) X(eglCreateContext) X(eglMakeCurrent) \
    X(eglDestroyContext) X(eglDestroySurface) X(eglGetCurrentDisplay) \
    X(eglGetCurrentContext) X(eglGetCurrentSurface) X(eglReleaseThread) \
    X(eglQuerySurface) X(eglQueryContext) X(eglSwapBuffers) X(eglSwapInterval) \
    X(eglWaitGL) X(eglWaitClient) X(eglGetProcAddress)
enum egl_operation {
    EGL_INVALID,
#define EGL_ENUM(name) CALL_##name,
    EGL_GUEST_ENTRIES(EGL_ENUM)
#undef EGL_ENUM
};

static enum egl_operation egl_operation_for(const char *entry)
{
#define EGL_MATCH(name) if (!strcmp(entry, #name)) return CALL_##name;
    EGL_GUEST_ENTRIES(EGL_MATCH)
#undef EGL_MATCH
    return EGL_INVALID;
}

static bool is_egl(const struct emu_hl_library *lib)
{
    return !strcmp(lib->name, "EGL") && !strcmp(lib->soname, "libEGL.so.1");
}

static uintptr_t intern_string(struct emu_arm64_vm *, const char *);
static uintptr_t lookup_open(struct emu_arm64_vm *, uintptr_t);
static uintptr_t lookup_symbol(struct emu_arm64_vm *, uintptr_t, uintptr_t);
static uintptr_t egl_library_token(void)
{
    pthread_mutex_lock(&lock);
    uintptr_t token = 0;
    for (size_t i = 0; i < library_count; ++i)
        if (is_egl(libraries[i].description)) { token = i+1; break; }
    pthread_mutex_unlock(&lock);
    return token;
}

static int egl_dispatch_arm64(struct emu_arm64_vm *vm, struct hostlib_symbol symbol,
    struct darling_emu_arm64_state *state, uintptr_t *fault)
{
    const enum egl_operation op = egl_operation_for(symbol.function->name);
    const uint64_t *x = state->x;
    const uintptr_t first = x[0];
    state->x[0] = 0;
    EGLDisplay d = egl_native(EGL_DPY, NULL, first);
    EGLint attrs[129], a = 0, b = 0;
    EGLBoolean ok = EGL_FALSE;
#define EGL_FN(name) ((__typeof__(&name))symbol.target)
#define EGL_FAIL(code) do { egl_error = (code); return 0; } while (0)
#define EGL_OUT(ptr,val) do { if ((ptr) && !emu_arm64_vm_write(vm,(ptr),&(val),sizeof(val))) { \
    *fault = (ptr); return -EFAULT; } } while (0)
    uintptr_t list = op == CALL_eglChooseConfig ? x[1] :
        op == CALL_eglCreatePbufferSurface ? x[2] : op == CALL_eglCreateContext ? x[3] : 0;
    attrs[0] = EGL_NONE;
    if (list) {
        for (size_t i = 0; ; ++i) {
            if (i == sizeof(attrs)/sizeof(*attrs)) EGL_FAIL(EGL_BAD_ATTRIBUTE);
            if (!emu_arm64_vm_read(vm, list, &attrs[i], sizeof(EGLint), false)) {
                *fault = list;
                return -EFAULT;
            }
            if (!(i & 1) && attrs[i] == EGL_NONE) break;
            list += sizeof(EGLint);
        }
    }
    switch (op) {
    case CALL_eglGetError:
        state->x[0] = EGL_FN(eglGetError)();
        if (egl_error) { state->x[0] = egl_error; egl_error = 0; }
        return 0;
    case CALL_eglGetDisplay:
        if (first) EGL_FAIL(EGL_BAD_PARAMETER);
        state->x[0] = egl_handle(EGL_DPY, NULL, EGL_FN(eglGetDisplay)(EGL_DEFAULT_DISPLAY));
        return 0;
    case CALL_eglGetPlatformDisplay: {
        EGLAttrib attr;
        if (x[1] || first != EGL_PLATFORM_SURFACELESS_MESA) EGL_FAIL(EGL_BAD_PARAMETER);
        if (x[2] && (!emu_arm64_vm_read(vm, x[2], &attr, sizeof(attr), false) ||
                     attr != EGL_NONE)) EGL_FAIL(EGL_BAD_ATTRIBUTE);
        state->x[0] = egl_handle(EGL_DPY, NULL,
            EGL_FN(eglGetPlatformDisplay)(first, EGL_DEFAULT_DISPLAY, NULL));
        return 0;
    }
    case CALL_eglGetProcAddress: {
        // Only return a translated call stub, including for core entry points.
        char name[256];
        if (emu_arm64_vm_read_string(vm, first, name, sizeof(name))) return 0;
        uintptr_t lib = !strncmp(name, "gl", 2) ?
            lookup_open(vm, intern_string(vm, "libGL.so.1")) : egl_library_token();
        state->x[0] = lookup_symbol(vm, lib, first);
        return 0;
    }
    case CALL_eglBindAPI: ok = EGL_FN(eglBindAPI)(first); break;
    case CALL_eglQueryAPI: state->x[0] = EGL_FN(eglQueryAPI)(); return 0;
    case CALL_eglReleaseThread: ok = EGL_FN(eglReleaseThread)(); break;
    case CALL_eglWaitGL: ok = EGL_FN(eglWaitGL)(); break;
    case CALL_eglWaitClient: ok = EGL_FN(eglWaitClient)(); break;
    case CALL_eglQueryString: {
        if (first && !d) EGL_FAIL(EGL_BAD_DISPLAY);
        const char *s = EGL_FN(eglQueryString)(d, x[1]);
        if (s && x[1] == EGL_EXTENSIONS)
            s = !d && strstr(s, "EGL_MESA_platform_surfaceless") ? "EGL_MESA_platform_surfaceless" : "";
        state->x[0] = intern_string(vm, s);
        return 0;
    }
    case CALL_eglGetCurrentDisplay:
        state->x[0] = egl_handle(EGL_DPY, NULL, EGL_FN(eglGetCurrentDisplay)());
        return 0;
    case CALL_eglGetCurrentContext:
    case CALL_eglGetCurrentSurface: {
        void *native = op == CALL_eglGetCurrentContext ?
            EGL_FN(eglGetCurrentContext)() : EGL_FN(eglGetCurrentSurface)(first);
        if (!native) return 0;
        pthread_mutex_lock(&lock);
        for (struct egl_object *p = egl_objects; p; p = p->next)
            if (p->object == native && p->kind == (op == CALL_eglGetCurrentContext ? EGL_CTX : EGL_SURF)) {
                state->x[0] = p->token;
                break;
            }
        pthread_mutex_unlock(&lock);
        return 0;
    }
    default:
        if (!d) EGL_FAIL(EGL_BAD_DISPLAY);
        switch (op) {
        case CALL_eglInitialize:
            ok = EGL_FN(eglInitialize)(d, &a, &b);
            if (ok) { EGL_OUT(x[1], a); EGL_OUT(x[2], b); }
            break;
        case CALL_eglTerminate:
            ok = EGL_FN(eglTerminate)(d);
            if (ok) egl_forget(d, 0);
            break;
        case CALL_eglGetConfigs:
        case CALL_eglChooseConfig: {
            unsigned i = op == CALL_eglGetConfigs ? 1 : 2;
            EGLint n = x[i+1];
            if (!x[i+2] || (x[i] && (n < 0 || n > 4096))) EGL_FAIL(EGL_BAD_PARAMETER);
            if (!x[i]) n = 0;
            EGLConfig *cfg = n ? calloc(n, sizeof(*cfg)) : NULL;
            if (n && !cfg) EGL_FAIL(EGL_BAD_ALLOC);
            ok = op == CALL_eglGetConfigs ? EGL_FN(eglGetConfigs)(d, cfg, n, &a) :
                EGL_FN(eglChooseConfig)(d, attrs, cfg, n, &a);
            for (int j = 0; ok && j < n && j < a; ++j) {
                uintptr_t token = egl_handle(EGL_CFG, d, cfg[j]);
                uintptr_t dest = x[i] + j * sizeof(token);
                if (!emu_arm64_vm_write(vm, dest, &token, sizeof(token))) {
                    free(cfg);
                    *fault = dest;
                    return -EFAULT;
                }
            }
            free(cfg);
            if (ok) EGL_OUT(x[i+2], a);
            break;
        }
        case CALL_eglGetConfigAttrib:
        case CALL_eglQuerySurface:
        case CALL_eglQueryContext:
            if (!x[3]) EGL_FAIL(EGL_BAD_PARAMETER);
            if (op == CALL_eglGetConfigAttrib)
                ok = EGL_FN(eglGetConfigAttrib)(d, egl_native(EGL_CFG,d,x[1]), x[2], &a);
            else if (op == CALL_eglQueryContext)
                ok = EGL_FN(eglQueryContext)(d, egl_native(EGL_CTX,d,x[1]), x[2], &a);
            else
                ok = EGL_FN(eglQuerySurface)(d, egl_native(EGL_SURF,d,x[1]), x[2], &a);
            if (ok) EGL_OUT(x[3], a);
            break;
        case CALL_eglCreatePbufferSurface:
            state->x[0] = egl_handle(EGL_SURF, d, EGL_FN(eglCreatePbufferSurface)(d,
                egl_native(EGL_CFG,d,x[1]), attrs));
            return 0;
        case CALL_eglCreateContext: {
            EGLContext shared = egl_native(EGL_CTX,d,x[2]);
            EGLConfig cfg = egl_native(EGL_CFG,d,x[1]);
            if (x[1] && !cfg) EGL_FAIL(EGL_BAD_CONFIG);
            if (x[2] && !shared) EGL_FAIL(EGL_BAD_CONTEXT);
            state->x[0] = egl_handle(EGL_CTX, d, EGL_FN(eglCreateContext)(d, cfg, shared, attrs));
            return 0;
        }
        case CALL_eglMakeCurrent: {
            EGLSurface draw = egl_native(EGL_SURF,d,x[1]), read = egl_native(EGL_SURF,d,x[2]);
            EGLContext context = egl_native(EGL_CTX,d,x[3]);
            if (x[3] && !context) EGL_FAIL(EGL_BAD_CONTEXT);
            if ((x[1] && !draw) || (x[2] && !read)) EGL_FAIL(EGL_BAD_SURFACE);
            ok = EGL_FN(eglMakeCurrent)(d, draw, read, context);
            break;
        }
        case CALL_eglDestroyContext:
        case CALL_eglDestroySurface:
            ok = op == CALL_eglDestroyContext ?
                EGL_FN(eglDestroyContext)(d, egl_native(EGL_CTX,d,x[1])) :
                EGL_FN(eglDestroySurface)(d, egl_native(EGL_SURF,d,x[1]));
            if (ok) egl_forget(d, x[1]);
            break;
        case CALL_eglSwapBuffers:
            ok = EGL_FN(eglSwapBuffers)(d, egl_native(EGL_SURF,d,x[1])); break;
        case CALL_eglSwapInterval:
            ok = EGL_FN(eglSwapInterval)(d, x[1]); break;
        default: return -ENOSYS;
        }
    }
    state->x[0] = ok;
    return 0;
#undef EGL_FN
#undef EGL_FAIL
#undef EGL_OUT
}
#undef EGL_GUEST_ENTRIES
