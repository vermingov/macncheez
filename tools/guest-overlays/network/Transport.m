// SPDX-License-Identifier: GPL-3.0-or-later
#import "Transport.h"

@interface FramerDefinition : NSObject
@property(copy) unsigned (^start)(NSObject *);
@property(copy) NSString *label;
@end
@implementation FramerDefinition @end

@interface FramerValues : NSObject
@property(strong) FramerDefinition *definition;
@property(strong) NSMutableDictionary *values;
@end
@implementation FramerValues @end
@interface FramerOptions : FramerValues @end
@implementation FramerOptions @end

NSObject *nw_framer_create_definition(const char *label, unsigned flags, unsigned (^start)(NSObject *)) {
    FramerDefinition *d = [FramerDefinition new];
    d.start = start;
    d.label = [NSString stringWithUTF8String:label];
    return d;
}
static FramerValues *values(Class cls, id definition) {
    FramerValues *v = [cls new];
    v.definition = definition;
    v.values = [NSMutableDictionary new];
    return v;
}
NSObject *nw_framer_create_options(NSObject *definition) {
    return values([FramerOptions class], definition);
}
NSObject *nw_framer_protocol_create_message(NSObject *definition) {
    return values([FramerValues class], definition);
}
void darling_store_option(NSObject *object, const char *key, id value) {
    NSString *name = [NSString stringWithUTF8String:key];
    NSMutableDictionary *dict = ((FramerValues *)object).values;
    @synchronized (dict) {
        if (value) [dict setObject:value forKey:name];
        else [dict removeObjectForKey:name];
    }
}
id darling_get_option(NSObject *object, const char *key) {
    NSMutableDictionary *dict = ((FramerValues *)object).values;
    @synchronized (dict) { return [dict objectForKey:[NSString stringWithUTF8String:key]]; }
}

static char stackKey;
static NSMutableArray *applications(NWConcrete_nw_parameters *p) {
    @synchronized (p) {
        NSMutableArray *list = objc_getAssociatedObject(p, &stackKey);
        if (!list) {
            list = [NSMutableArray new];
            if (p->tls) [list addObject:p->tls];
            objc_setAssociatedObject(p, &stackKey, list, 1);
        }
        return list;
    }
}
PLUS_ONE id nw_parameters_copy_default_protocol_stack(id p) { return p; }
void nw_protocol_stack_clear_application_protocols(NWConcrete_nw_parameters *p) {
    [applications(p) removeAllObjects];
    p->tls = nil;
}
void nw_protocol_stack_prepend_application_protocol(NWConcrete_nw_parameters *p, id option) {
    [applications(p) insertObject:option atIndex:0];
    if ([option isKindOfClass:[DarlingNWTLSOptions class]]) p->tls = option;
}
void nw_protocol_stack_iterate_application_protocols(id p, void (^visit)(id)) {
    NSMutableArray *list = [applications(p) copy];
    for (size_t i = 0; i < list.count; i++) visit(list[i]);
}
PLUS_ONE id nw_protocol_stack_copy_transport_protocol(NWConcrete_nw_parameters *p) {
    return p->transport_options;
}
void nw_protocol_stack_set_transport_protocol(NWConcrete_nw_parameters *p, id options) {
    int kind = darling_nw_protocol_options_protocol(options);
    if (kind) { p->transport = kind; p->transport_options = options; }
}
PLUS_ONE id nw_protocol_copy_tls_definition(void) { return @"tls"; }
PLUS_ONE id nw_protocol_copy_tcp_definition(void) { return @"tcp"; }
PLUS_ONE id nw_protocol_copy_udp_definition(void) { return @"udp"; }
PLUS_ONE id nw_protocol_options_copy_definition(id option) {
    if ([option isKindOfClass:[FramerOptions class]]) return ((FramerOptions *)option).definition;
    if ([option isKindOfClass:[DarlingNWTLSOptions class]]) return nw_protocol_copy_tls_definition();
    switch (darling_nw_protocol_options_protocol(option)) {
        case 1: return nw_protocol_copy_tcp_definition();
        case 2: return nw_protocol_copy_udp_definition();
        default: return nil;
    }
}
bool nw_protocol_definition_is_equal(NSObject *a, NSObject *b) { return [a isEqual:b]; }

@class StreamConnection;
@interface StreamFramer : NSObject {
@public
    __weak StreamConnection *owner;
    FramerOptions *options;
    NSMutableData *input;
    bool ready, throughIn, throughOut, finalInput, parsing, stopped;
    size_t minimum, generation, offset;
    NSData *output;
    id context;
    bool complete;
    Completion completion;
}
@property(copy) size_t (^onInput)(NSObject *);
@property(copy) void (^onOutput)(NSObject *, NSObject *, size_t, bool);
@property(copy) void (^onWake)(NSObject *);
@property(copy) bool (^onStop)(NSObject *);
@property(copy) void (^onCleanup)(NSObject *);
- (void)finish;
@end
@implementation StreamFramer
- (void)finish {
    if (stopped) return;
    stopped = 1;
    generation++;
    if (self.onStop) self.onStop(self);
    if (self.onCleanup) self.onCleanup(self);
    self.onInput = nil;
    self.onOutput = nil;
    self.onWake = nil;
    self.onStop = nil;
    self.onCleanup = nil;
    owner = nil;
}
@end

@interface StreamConnection : NWConcrete_nw_connection {
@public
    NSMutableArray *pending, *layers, *deferred, *waitingReads;
    StreamFramer *current;
    DarlingNWRx *readRequest;
    bool closed, established, scheduled, negotiatingTLS;
}
- (void)advance;
- (void)resume;
- (void)sendFrom:(size_t)index data:(NSData *)data context:(id)ctx
        complete:(bool)complete completion:(Completion)completion;
@end

// The base owns the socket, dispatch sources, TLS verification and all I/O.
// Run the protocol callbacks on the same serial queue as the transport.
@implementation StreamConnection
- (void)dealloc {
    for (size_t i = 0; i < layers.count; i++) [layers[i] finish];
}
- (void)drain {
    if (closed || !current) {
        while (waitingReads.count) {
            DarlingNWRx *rx = waitingReads[0];
            [waitingReads removeObjectAtIndex:0];
            [super addReceive:rx];
        }
    }
    while (deferred.count) {
        Block block = deferred[0];
        [deferred removeObjectAtIndex:0];
        block();
    }
}
- (void)deliverState:(unsigned)state error:(id)error {
    if (state == Ready) {
        negotiatingTLS = 0;
        [self resume];
        return;
    }
    if (state == Failed || state == Cancelled) {
        closed = 1;
        for (size_t i = layers.count; i; i--) [layers[i-1] finish];
        [self drain];
    }
    [super deliverState:state error:error];
}
- (void)addReceive:(DarlingNWRx *)rx {
    if (closed || (established && !current)) [super addReceive:rx];
    else [waitingReads addObject:rx];
}
- (void)completeRx:(DarlingNWRx *)rx data:(NSData *)data complete:(bool)complete
           context:(id)ctx domain:(int)domain code:(int)code {
    if (rx != readRequest) {
        [super completeRx:rx data:data complete:complete context:ctx domain:domain code:code];
        return;
    }
    readRequest = nil;
    if (code) return; // the transport delivers its terminal state separately
    if (data) [current->input appendData:data];
    current->finalInput = complete;
    [self resume];
}
- (void)resume {
    if (scheduled || closed) return;
    scheduled = 1;
    dispatch_async(io, ^{ self->scheduled = 0; [self advance]; });
}
- (void)advance {
    if (closed || negotiatingTLS) return;
    if (readRequest && current->throughIn && receives.count && receives[0] == readRequest) {
        // A timer may finish negotiation while a socket read is pending.
        [receives removeObjectAtIndex:0];
        readRequest = nil;
        [self updateSources];
    }
    if (current && current->throughIn) {
        if (current->input.length) {
            [rbuf replaceBytesInRange:(Range){0,0} withBytes:current->input.bytes length:current->input.length];
            current->input = [NSMutableData new];
        }
        if (current->finalInput) eofDelivered = 0;
        if (!current->ready) return;
        current = nil;
    }
    if (!current) {
        if (!pending.count) {
            if (!established) {
                established = 1;
                [super deliverState:Ready error:nil];
            }
            [self drain];
            return;
        }
        id next = pending[0];
        [pending removeObjectAtIndex:0];
        if ([next isKindOfClass:[DarlingNWTLSOptions class]] && !parameters->tls && !rbuf.length) {
            parameters->tls = next;
            negotiatingTLS = 1;
            [super connected];
            return;
        }
        if (![next isKindOfClass:[FramerOptions class]]) {
            [self failWithDomain:1 code:45];
            return;
        }
        current = [StreamFramer new];
        current->owner = self;
        current->options = next;
        current->input = [NSMutableData new];
        current->minimum = 1;
        [layers addObject:current];
        unsigned result = current->options.definition.start(current);
        if (result == 1) current->ready = 1;
        if (result != 1 && result != 2) { [self failWithDomain:1 code:22]; return; }
        [self resume];
        return;
    }
    if (current->ready && !established && !pending.count) {
        established = 1;
        [super deliverState:Ready error:nil];
    }
    if (established) [self drain];
    if (readRequest || !current.onInput) return;
    size_t available = current->input.length;
    if (available >= current->minimum || current->finalInput) {
        current->parsing = 1;
        size_t need = current.onInput(current);
        current->parsing = 0;
        if (closed) return;
        if (current->throughIn) { [self resume]; return; }
        if (current->finalInput && current->input.length == available) {
            [self failWithDomain:1 code:100];
            return;
        }
        current->minimum = need ? need : 1;
        if (current->input.length < available && (current->input.length >= current->minimum || current->finalInput)) {
            [self resume];
            return;
        }
    }
    readRequest = [DarlingNWRx new];
    readRequest->minimum = 1;
    readRequest->maximum = 65536;
    [super addReceive:readRequest];
}
- (void)addSend:(NSData *)data context:(id)ctx complete:(bool)complete completion:(Completion)completion {
    if (closed || established) {
        [self sendFrom:layers.count data:data context:ctx complete:complete completion:completion];
    } else {
        __weak StreamConnection *weak = self;
        [deferred addObject:^{ [weak addSend:data context:ctx complete:complete completion:completion]; }];
    }
}
- (void)sendFrom:(size_t)index data:(NSData *)data context:(id)ctx
        complete:(bool)complete completion:(Completion)completion {
    while (!closed && index) {
        StreamFramer *f = layers[--index];
        if (f->throughOut) continue;
        f->offset = 0;
        f->output = data;
        f->context = ctx;
        f->complete = complete;
        f->completion = completion;
        if (f.onOutput) f.onOutput(f, nw_framer_message_create(f), data.length, complete);
        if (f->completion) {
            if (!closed) [self failWithDomain:1 code:100];
            [super addSend:nil context:nil complete:0 completion:f->completion];
        }
        f->completion = nil;
        f->output = nil;
        f->context = nil;
        return;
    }
    [super addSend:data context:ctx complete:complete completion:completion];
}
@end

PLUS_ONE id nw_connection_create(id endpoint, NWConcrete_nw_parameters *p) {
    NSMutableArray *stack = [applications(p) mutableCopy];
    if (stack.count && p->tls && stack[stack.count-1] == p->tls) [stack removeObjectAtIndex:stack.count-1];
    if (!stack.count) return [[NWConcrete_nw_connection alloc] initWithEndpoint:endpoint parameters:p];
    NWConcrete_nw_parameters *snapshot = nw_parameters_create();
    snapshot->transport = p->transport;
    snapshot->transport_options = p->transport_options;
    snapshot->tls = p->tls;
    StreamConnection *c = [[StreamConnection alloc] initWithEndpoint:endpoint parameters:snapshot];
    c->layers = [NSMutableArray new];
    c->waitingReads = [NSMutableArray new];
    c->deferred = [NSMutableArray new];
    c->pending = [NSMutableArray new];
    for (size_t i = stack.count; i; i--) [c->pending addObject:stack[i-1]];
    return c;
}

#define FRAME ((StreamFramer *)raw)
NSObject *nw_framer_copy_options(NSObject *raw) { return FRAME->options; }
NSObject *nw_framer_message_create(NSObject *raw) {
    return nw_framer_protocol_create_message(FRAME->options.definition);
}
void nw_framer_set_input_handler(NSObject *raw, size_t (^handler)(NSObject *)) { FRAME.onInput = handler; }
void nw_framer_set_output_handler(NSObject *raw, void (^handler)(NSObject *, NSObject *, size_t, bool)) {
    FRAME.onOutput = handler;
}
void nw_framer_set_stop_handler(NSObject *raw, bool (^handler)(NSObject *)) { FRAME.onStop = handler; }
void nw_framer_set_cleanup_handler(NSObject *raw, void (^handler)(NSObject *)) { FRAME.onCleanup = handler; }
void nw_framer_set_wakeup_handler(NSObject *raw, void (^handler)(NSObject *)) { FRAME.onWake = handler; }
void nw_framer_mark_ready(NSObject *raw) {
    FRAME->ready = 1;
    [FRAME->owner resume];
}
void darling_framer_failed(NSObject *raw, int domain, int code) {
    [FRAME->owner failWithDomain:domain code:code ? code : 100];
}
void nw_framer_mark_failed_with_error(NSObject *raw, int code) { darling_framer_failed(raw, 1, code); }
bool nw_framer_prepend_application_protocol(NSObject *raw, NSObject *options) {
    StreamConnection *c = FRAME->owner;
    if (!c || FRAME->ready || c->closed) return 0;
    if (![options isKindOfClass:[FramerOptions class]] &&
        !([options isKindOfClass:[DarlingNWTLSOptions class]] && !c->parameters->tls &&
          c->parameters->transport == 1)) return 0;
    [c->pending insertObject:options atIndex:0];
    return 1;
}
void nw_framer_pass_through_input(NSObject *raw) {
    FRAME->throughIn = 1;
    [FRAME->owner resume];
}
void nw_framer_pass_through_output(NSObject *raw) { FRAME->throughOut = 1; }
void nw_framer_schedule_wakeup(NSObject *raw, uint64_t milliseconds) {
    StreamConnection *c = FRAME->owner;
    size_t stamp = ++FRAME->generation;
    if (!c || milliseconds > __INT64_MAX__ / 1000000) return;
    __weak StreamFramer *weak = FRAME;
    dispatch_after(dispatch_time(0, milliseconds * 1000000), c->io, ^{
        StreamFramer *f = weak;
        if (f && stamp == f->generation && f.onWake) f.onWake(f);
    });
}
bool nw_framer_parse_input(NSObject *raw, size_t minimum, size_t maximum, unsigned char *temp,
                           INLINE_BLOCK size_t (^parse)(unsigned char *, size_t, bool)) {
    StreamFramer *f = FRAME;
    size_t n = f->input.length;
    if (!f->parsing || maximum < minimum || (n < minimum && !f->finalInput)) return 0;
    if (n > maximum) n = maximum;
    unsigned char *bytes = f->input.mutableBytes;
    if (temp && n) {
        __builtin_memcpy(temp, bytes, n);
        bytes = temp;
    }
    f->parsing = 0;
    size_t used = parse(n ? bytes : 0, n, f->finalInput && n == f->input.length);
    f->parsing = 1;
    if (used > n) return 0;
    if (used) [f->input replaceBytesInRange:(Range){0,used} withBytes:0 length:0];
    return 1;
}
static size_t below(StreamConnection *c, StreamFramer *f) {
    size_t i = c->layers.count;
    while (i && c->layers[i-1] != f) i--;
    return i ? i-1 : 0;
}
void nw_framer_write_output(NSObject *raw, const unsigned char *bytes, size_t length) {
    StreamConnection *c = FRAME->owner;
    if (!c || c->closed) return;
    [c sendFrom:below(c, FRAME) data:[NSData dataWithBytes:bytes length:length]
         context:nil complete:0 completion:^(id error) {}];
}
bool nw_framer_write_output_no_copy(NSObject *raw, size_t length) {
    StreamFramer *f = FRAME;
    StreamConnection *c = f->owner;
    if (!c || c->closed || !f->completion || length > f->output.length - f->offset) return 0;
    bool last = length == f->output.length - f->offset;
    NSData *part = last && !f->offset ? f->output : [f->output subdataWithRange:(Range){f->offset,length}];
    f->offset += length;
    Completion done = last ? f->completion : ^(id error) {};
    if (last) f->completion = nil;
    [c sendFrom:below(c, f) data:part context:f->context complete:last && f->complete completion:done];
    return 1;
}
