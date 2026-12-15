// SPDX-License-Identifier: GPL-3.0-or-later
// HIServices client for a single, private Linux accessibility connection.
#include "AX.h"
#include "Channel.h"

extern void dispatch_once_f(long *, void *, void (*)(void *));
extern unsigned char CFStringGetCString(Ref, char *, long, unsigned);
extern Ref CFStringCreateWithBytes(Ref, const unsigned char *, long, unsigned, unsigned char);
extern Ref CFArrayCreateMutable(Ref, long, Ref);
extern void CFArrayAppendValue(Ref, Ref);
extern void *malloc(size_t);
extern void free(void *);
extern void *memcpy(void *, Ref, size_t);
extern int memcmp(Ref, Ref, size_t);
enum { UTF8 = 0x08000100 };

// x86_64 ABI of Darling CoreFoundation's CFRuntime.h
typedef struct {
    long version;
    const char *name;
    void (*init)(Ref);
    Ref (*copy)(Ref, Ref);
    void (*finalize)(Ref);
    unsigned char (*equal)(Ref, Ref);
    unsigned long (*hash)(Ref);
    Ref (*format)(Ref, Ref), (*debug)(Ref);
    void (*reclaim)(Ref);
    uint32_t (*refcount)(intptr_t, Ref);
    uintptr_t alignment;
} RuntimeClass;
typedef struct {
    uintptr_t isa;
    uint32_t info, rc;
} Base;
extern TypeID _CFRuntimeRegisterClass(const RuntimeClass *);
extern Ref _CFRuntimeCreateInstance(Ref, TypeID, long, unsigned char *);

struct AXElement {
    Base base;
    int pid;
    uint64_t id;
};
typedef struct {
    Base base;
    unsigned type;
    unsigned char data[32];
} Value;
static TypeID elementID, valueID;
static long once;
static size_t valueSize(unsigned type) {
    static const unsigned sizes[] = {0, 16, 16, 32, 16, 4};
    return type < sizeof sizes / sizeof *sizes ? sizes[type] : 0;
}
static unsigned char equalElements(Ref a, Ref b) {
    Element x = a, y = b;
    return x->pid == y->pid && x->id == y->id;
}
static unsigned long hashElement(Ref obj) {
    Element e = obj;
    return e->id ^ ((uint64_t)e->pid << 32);
}
static unsigned char equalValues(Ref a, Ref b) {
    const Value *x = a, *y = b;
    return x->type == y->type && !memcmp(x->data, y->data, valueSize(x->type));
}
static unsigned long hashValue(Ref obj) {
    const Value *v = obj;
    unsigned long h = v->type;
    for (size_t i = 0; i < valueSize(v->type); i++)
        h = h * 33 + v->data[i];
    return h;
}
static void registerTypes(void *unused) {
    static const RuntimeClass element = {.name = "AXUIElement", .equal = equalElements, .hash = hashElement};
    static const RuntimeClass value = {.name = "AXValue", .equal = equalValues, .hash = hashValue};
    elementID = _CFRuntimeRegisterClass(&element);
    valueID = _CFRuntimeRegisterClass(&value);
}
TypeID AXUIElementGetTypeID(void) {
    dispatch_once_f(&once, NULL, registerTypes);
    return elementID;
}
TypeID AXValueGetTypeID(void) {
    dispatch_once_f(&once, NULL, registerTypes);
    return valueID;
}

Ref AXValueCreate(unsigned type, Ref bytes) {
    if (!bytes || !valueSize(type))
        return NULL;
    Value *v = (Value *)_CFRuntimeCreateInstance(NULL, AXValueGetTypeID(), sizeof(*v) - sizeof(Base), NULL);
    if (!v)
        return NULL;
    v->type = type;
    // The AXValue contract requires a pointer to the type supplied by the
    // caller. The size table caps all five fixed-width payloads at 32 bytes.
    memcpy(v->data, bytes, valueSize(type));
    return v;
}
unsigned AXValueGetType(Ref obj) {
    return obj && CFGetTypeID(obj) == AXValueGetTypeID() ? ((const Value *)obj)->type : 0;
}
bool AXValueGetValue(Ref obj, unsigned type, void *out) {
    if (!out || !type || AXValueGetType(obj) != type)
        return false;
    memcpy(out, ((const Value *)obj)->data, valueSize(type));
    return true;
}
static Element create(int pid, uint64_t id) {
    struct AXElement *e =
        (void *)_CFRuntimeCreateInstance(NULL, AXUIElementGetTypeID(), sizeof(*e) - sizeof(Base), NULL);
    if (!e)
        return NULL;
    e->pid = pid;
    e->id = id;
    return e;
}
Element AXUIElementCreateSystemWide(void) { return create(0, 0); }
Element AXUIElementCreateApplication(int pid) { return pid > 0 ? create(pid, 0) : NULL; }
static bool valid(Element e) { return e && CFGetTypeID(e) == AXUIElementGetTypeID(); }
Error AXUIElementGetPid(Element e, int *out) {
    if (!out || !valid(e))
        return IllegalArgument;
    *out = e->pid;
    return Success;
}

// Little-endian, one request and one response per packet. See ax.py.
typedef struct {
    unsigned char op, verb;
    uint16_t reserved;
    int pid;
    uint64_t id;
    char key[64];
} Request;
typedef struct {
    int error;
    unsigned kind;
    int pid;
    unsigned count;
    unsigned char data[];
} Response;
_Static_assert(sizeof(Request) == 80 && sizeof(Response) == 16, "AX protocol");
enum { Empty, Text, Boolean, Node, Nodes, Names, Point, Size };
static Error decode(const Response *r, size_t n, Ref *out) {
    if (r->error)
        return r->error;
    if (!out)
        return r->kind == Empty && !n ? Success : CannotComplete;
    switch (r->kind) {
    case Text:
        *out = CFStringCreateWithBytes(NULL, r->data, n, UTF8, false);
        break;
    case Boolean:
        *out = CFRetain(r->count ? kCFBooleanTrue : kCFBooleanFalse);
        break;
    case Point:
    case Size:
        if (n != 16)
            return CannotComplete;
        *out = AXValueCreate(r->kind == Point ? 1 : 2, r->data);
        break;
    case Node:
    case Nodes:
    case Names: {
        if (r->count > 4096 || (r->kind == Node && r->count != 1) ||
            (r->kind != Names && (n != 8 * r->count || r->pid <= 0)))
            return CannotComplete;
        Ref arr = r->kind == Node ? NULL : CFArrayCreateMutable(NULL, r->count, &kCFTypeArrayCallBacks);
        if (!arr && r->kind != Node)
            return Failure;
        size_t pos = 0;
        for (unsigned i = 0; i < r->count; i++) {
            Ref item;
            if (r->kind == Names) {
                size_t start = pos;
                while (pos < n && r->data[pos])
                    pos++;
                if (pos == n || pos == start) {
                    CFRelease(arr);
                    return CannotComplete;
                }
                item = CFStringCreateWithBytes(NULL, r->data + start, pos - start, UTF8, false);
                pos++;
            } else {
                // The count and exact byte length were validated before the loop.
                uint64_t id;
                memcpy(&id, r->data + pos, sizeof(id));
                pos += sizeof(id);
                item = create(r->pid, id);
            }
            if (!arr) {
                *out = item;
                return item ? Success : Failure;
            }
            if (!item) {
                CFRelease(arr);
                return Failure;
            }
            CFArrayAppendValue(arr, item);
            CFRelease(item);
        }
        if (pos != n) {
            CFRelease(arr);
            return CannotComplete;
        }
        *out = arr;
        break;
    }
    default:
        return CannotComplete;
    }
    return *out ? Success : Failure;
}
static Error sendRequest(const Request *q, Ref *out) {
    Response *r = malloc(65536);
    if (!r)
        return Failure;
    long n = DarlingDesktopExchange(q, sizeof *q, r, 65536);
    Error err = n <= 0 ? Disabled : n < (long)sizeof(*r) ? CannotComplete : decode(r, n - sizeof(*r), out);
    free(r);
    return err;
}
static Error exchange(Element e, char verb, Ref key, Ref *out) {
    if (out)
        *out = NULL;
    Request q = {.op = 'A', .verb = verb};
    if (verb != 'T' && verb != 'P') {
        if (!valid(e))
            return IllegalArgument;
        q.pid = e->pid;
        q.id = e->id;
    }
    if (key &&
        (CFGetTypeID(key) != CFStringGetTypeID() || !CFStringGetCString(key, q.key, sizeof q.key, UTF8)))
        return IllegalArgument;
    return sendRequest(&q, out);
}
bool AXIsProcessTrustedWithOptions(Ref options) {
    bool prompt = options && CFGetTypeID(options) == CFDictionaryGetTypeID() &&
                  CFDictionaryGetValue(options, kAXTrustedCheckOptionPrompt) == kCFBooleanTrue;
    return exchange(NULL, prompt ? 'P' : 'T', NULL, NULL) == Success;
}
bool AXIsProcessTrusted(void) { return AXIsProcessTrustedWithOptions(NULL); }
Error AXUIElementCopyAttributeValue(Element e, Ref key, Ref *out) {
    return key && out ? exchange(e, 'G', key, out) : IllegalArgument;
}
Error AXUIElementCopyAttributeNames(Element e, Ref *out) {
    return out ? exchange(e, 'N', NULL, out) : IllegalArgument;
}
Error AXUIElementCopyActionNames(Element e, Ref *out) {
    return out ? exchange(e, 'L', NULL, out) : IllegalArgument;
}
Error AXUIElementCopyActionDescription(Element e, Ref name, Ref *out) {
    return name && out ? exchange(e, 'D', name, out) : IllegalArgument;
}
Error AXUIElementPerformAction(Element e, Ref name) {
    return name ? exchange(e, 'A', name, NULL) : IllegalArgument;
}

static Error arrayValue(Element e, Ref key, Ref *array) {
    Error err = AXUIElementCopyAttributeValue(e, key, array);
    if (err)
        return err;
    if (CFGetTypeID(*array) == CFArrayGetTypeID())
        return Success;
    CFRelease(*array);
    return IllegalArgument;
}
Error AXUIElementGetAttributeValueCount(Element e, Ref key, long *count) {
    if (!count)
        return IllegalArgument;
    Ref array;
    Error err = arrayValue(e, key, &array);
    if (err)
        return err;
    *count = CFArrayGetCount(array);
    CFRelease(array);
    return Success;
}
Error AXUIElementCopyAttributeValues(Element e, Ref key, long start, long max, Ref *out) {
    if (!out || start < 0 || max < 0)
        return IllegalArgument;
    *out = NULL;
    Ref array;
    Error err = arrayValue(e, key, &array);
    if (err)
        return err;
    long count = CFArrayGetCount(array);
    if (start > count)
        err = IllegalArgument;
    else {
        long size = max < count - start ? max : count - start;
        *out = CFArrayCreateMutable(NULL, size, &kCFTypeArrayCallBacks);
        if (!*out)
            err = Failure;
        else
            for (long i = 0; i < size; i++)
                CFArrayAppendValue(*out, CFArrayGetValueAtIndex(array, start + i));
    }
    CFRelease(array);
    return err;
}
Error AXUIElementCopyMultipleAttributeValues(Element e, Ref keys, unsigned options, Ref *out) {
    if (!out || !valid(e) || !keys || CFGetTypeID(keys) != CFArrayGetTypeID())
        return IllegalArgument;
    *out = NULL;
    long count = CFArrayGetCount(keys);
    Ref result = CFArrayCreateMutable(NULL, count, &kCFTypeArrayCallBacks);
    if (!result)
        return Failure;
    for (long i = 0; i < count; i++) {
        Ref value = NULL;
        Error err = AXUIElementCopyAttributeValue(e, CFArrayGetValueAtIndex(keys, i), &value);
        if (err && !(options & 1))
            value = AXValueCreate(5, &err);
        if (!value) {
            CFRelease(result);
            return err ? err : Failure;
        }
        CFArrayAppendValue(result, value);
        CFRelease(value);
    }
    *out = result;
    return Success;
}
Error AXUIElementIsAttributeSettable(Element e, Ref key, unsigned char *out) {
    if (!out)
        return IllegalArgument;
    *out = false;
    Ref value;
    Error err = AXUIElementCopyAttributeValue(e, key, &value);
    if (!err)
        CFRelease(value);
    return err;
}
Error AXUIElementSetAttributeValue(Element e, Ref key, Ref value) {
    return valid(e) && key && value ? AttributeUnsupported : IllegalArgument;
}
Error AXUIElementCopyParameterizedAttributeNames(Element e, Ref *out) {
    if (!valid(e) || !out)
        return IllegalArgument;
    *out = CFArrayCreate(NULL, NULL, 0, &kCFTypeArrayCallBacks);
    return *out ? Success : Failure;
}
Error AXUIElementCopyParameterizedAttributeValue(Element e, Ref key, Ref parameter, Ref *out) {
    if (!valid(e) || !key || !parameter || !out)
        return IllegalArgument;
    *out = NULL;
    return ParameterUnsupported;
}
Error AXUIElementCopyElementAtPosition(Element e, float x, float y, Element *out) {
    if (!valid(e) || !out)
        return IllegalArgument;
    *out = NULL;
    if (!__builtin_isfinite(x) || !__builtin_isfinite(y))
        return IllegalArgument;
    Request q = {.op = 'A', .verb = 'H', .pid = e->pid, .id = e->id};
    float point[] = {x, y};
    memcpy(q.key, point, sizeof point);
    Ref item = NULL;
    Error err = sendRequest(&q, &item);
    if (!err && !valid(item)) {
        if (item)
            CFRelease(item);
        return CannotComplete;
    }
    *out = item;
    return err;
}
Error AXUIElementSetMessagingTimeout(Element e, float timeout) {
    return valid(e) && timeout >= 0 ? NotImplemented : IllegalArgument;
}
