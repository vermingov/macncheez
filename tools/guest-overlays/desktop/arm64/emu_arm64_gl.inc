// SPDX-License-Identifier: GPL-3.0-or-later
#include <GL/gl.h>
static const struct emu_hl_library gl_library = { .name = "GL", .soname = "libGL.so.1" };
struct gl_entry { struct emu_hl_func fn; const char *sig; };
static const struct gl_entry gl_entries[] = {
#include "emu_arm64_gl_entries.inc"
};

static const struct emu_hl_func *gl_find_entry(const char *name)
{
    for (size_t i = 0; i < sizeof(gl_entries)/sizeof(*gl_entries); ++i)
        if (!strcmp(gl_entries[i].fn.name, name)) return &gl_entries[i].fn;
    return NULL;
}

static _Thread_local GLenum gl_bridge_error;

static int gl_reject(GLenum error)
{
    if (!gl_bridge_error) gl_bridge_error = error;
    return 0;
}

static int gl_dispatch_arm64(struct emu_arm64_vm *vm, struct hostlib_symbol symbol,
    struct darling_emu_arm64_state *state, uintptr_t *fault)
{
    const struct gl_entry *entry = (const struct gl_entry *)symbol.function;
    const uint64_t *x = state->x;
    if (gl_bridge_error && !strcmp(entry->fn.name, "glGetError")) {
        state->x[0] = gl_bridge_error;
        gl_bridge_error = GL_NO_ERROR;
        return 0;
    }
    if (!strcmp(entry->fn.name, "glGetIntegerv")) {
        GLint values[16] = {0};
        size_t n = 1;
        switch ((GLenum)x[0]) {
        // The driver chooses the output count from the token. Never pass
        // through a variable-length or unknown query with fixed storage.
        case GL_NUM_EXTENSIONS: case GL_MAJOR_VERSION: case GL_MINOR_VERSION:
        case GL_CONTEXT_PROFILE_MASK: case GL_CONTEXT_FLAGS: case GL_MAX_TEXTURE_SIZE:
        case GL_MAX_CUBE_MAP_TEXTURE_SIZE: case GL_MAX_RECTANGLE_TEXTURE_SIZE:
        case GL_MAX_RENDERBUFFER_SIZE: case GL_MAX_SAMPLES: case GL_SAMPLE_BUFFERS:
        case GL_SAMPLES: case GL_RED_BITS: case GL_GREEN_BITS: case GL_BLUE_BITS:
        case GL_ALPHA_BITS: case GL_DEPTH_BITS: case GL_STENCIL_BITS:
        case GL_MAX_TEXTURE_IMAGE_UNITS: case GL_MAX_COMBINED_TEXTURE_IMAGE_UNITS:
        case GL_MAX_VERTEX_ATTRIBS: case GL_MAX_TEXTURE_UNITS: case GL_MAX_DRAW_BUFFERS:
        case GL_MAX_COLOR_ATTACHMENTS: case GL_PACK_ALIGNMENT: case GL_UNPACK_ALIGNMENT:
        case GL_PACK_ROW_LENGTH: case GL_UNPACK_ROW_LENGTH: case GL_CURRENT_PROGRAM:
        case GL_ARRAY_BUFFER_BINDING: case GL_ELEMENT_ARRAY_BUFFER_BINDING:
        case GL_DRAW_FRAMEBUFFER_BINDING: case GL_READ_FRAMEBUFFER_BINDING:
        case GL_RENDERBUFFER_BINDING: case GL_VERTEX_ARRAY_BINDING:
        case GL_ACTIVE_TEXTURE: case GL_TEXTURE_BINDING_2D:
            break;
        case GL_MODELVIEW_MATRIX: case GL_PROJECTION_MATRIX: case GL_TEXTURE_MATRIX:
        case GL_TRANSPOSE_MODELVIEW_MATRIX: case GL_TRANSPOSE_PROJECTION_MATRIX:
        case GL_TRANSPOSE_TEXTURE_MATRIX: case GL_COLOR_MATRIX: case GL_TRANSPOSE_COLOR_MATRIX:
            n = 16; break;
        case GL_VIEWPORT: case GL_SCISSOR_BOX: case GL_COLOR_WRITEMASK:
        case GL_COLOR_CLEAR_VALUE: case GL_BLEND_COLOR:
            n = 4; break;
        case GL_MAX_VIEWPORT_DIMS: case GL_DEPTH_RANGE: case GL_ALIASED_LINE_WIDTH_RANGE:
        case GL_ALIASED_POINT_SIZE_RANGE: case GL_POINT_SIZE_RANGE: case GL_LINE_WIDTH_RANGE:
            n = 2; break;
        default: return gl_reject(GL_INVALID_ENUM);
        }
        ((__typeof__(&glGetIntegerv))symbol.target)(x[0], values);
        if (!emu_arm64_vm_write(vm, x[1], values, n * sizeof(GLint))) {
            *fault = x[1]; return -EFAULT;
        }
        return 0;
    }
    if (!strcmp(entry->fn.name, "glReadPixels")) {
        int w = x[2], h = x[3];
        if (w < 0 || h < 0 || w > 4096 || h > 4096 || x[4] != GL_RGBA || x[5] != GL_UNSIGNED_BYTE)
            return gl_reject(GL_INVALID_OPERATION);
        // The GL state can change the memory layout or turn the address into
        // a buffer offset. Only read back tightly packed RGBA8 into client memory.
        void (*get)(GLenum, GLint *) = NULL;
        pthread_mutex_lock(&lock);
        for (size_t i = 0; i < library_count; ++i)
            if (libraries[i].description == &gl_library)
                get = dlsym(libraries[i].dso, "glGetIntegerv");
        pthread_mutex_unlock(&lock);
        if (!get) return gl_reject(GL_INVALID_OPERATION);
        const GLenum require_zero[] = {GL_PIXEL_PACK_BUFFER_BINDING, GL_PACK_ROW_LENGTH,
            GL_PACK_SKIP_ROWS, GL_PACK_SKIP_PIXELS};
        GLint value = 0;
        for (size_t i = 0; i < sizeof(require_zero)/sizeof(*require_zero); ++i) {
            get(require_zero[i], &value);
            if (value) return gl_reject(GL_INVALID_OPERATION);
        }
        get(GL_PACK_ALIGNMENT, &value);
        if (value > 4 && (w & 1)) return gl_reject(GL_INVALID_OPERATION);
        size_t bytes = (size_t)w * h * 4;
        if (!bytes) return 0;
        void *copy = calloc(1, bytes);
        if (!copy) return gl_reject(GL_OUT_OF_MEMORY);
        ((__typeof__(&glReadPixels))symbol.target)(x[0], x[1], w, h, x[4], x[5], copy);
        bool ok = emu_arm64_vm_write(vm, x[6], copy, bytes);
        free(copy);
        if (!ok) { *fault = x[6]; return -EFAULT; }
        return 0;
    }
    struct emu_host_call call = {0};
    unsigned gp = 0, fp = 0;
    for (const char *p = entry->sig + 2; *p; ++p) {
        bool floating = *p == 'f' || *p == 'd';
        uint64_t value = floating ? state->v[fp++][0] : x[gp++];
        if (*p != 'd') value = (uint32_t)value;
        emu_host_call_add(&call, floating, value);
    }
    const struct emu_aapcs64_ret result = emu_host_call_run(&call, symbol.target);
    if (*entry->sig == 'S') state->x[0] = intern_string(vm, (const char *)(uintptr_t)result.x0);
    else if (*entry->sig == 'b') state->x[0] = (uint8_t)result.x0;
    else if (*entry->sig != 'v') state->x[0] = (uint32_t)result.x0;
    return 0;
}
