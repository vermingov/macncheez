// SPDX-License-Identifier: GPL-3.0-or-later
#import "Events.h"
#include <stddef.h>
#include <stdint.h>

_Static_assert(offsetof(MIDIEventList,packet) == 8 && offsetof(MIDIEventPacket,words) == 12, "packet layout");
MIDIEventPacket *MIDIEventListInit(MIDIEventList *list, int protocol) {
    if (!list) return NULL;
    list->protocol = protocol;
    list->numPackets = 0;
    return list->packet;
}

MIDIEventPacket *MIDIEventListAdd(MIDIEventList *list, size_t size, MIDIEventPacket *current,
                                  unsigned long long time, size_t count, const unsigned *words) {
    const size_t header = offsetof(MIDIEventPacket,words);
    if (!list || !current || !count || !words || size > 65536 || size < 8 + header ||
        count > (size - header) / 4) return NULL;
    size_t offset = (uintptr_t)current - (uintptr_t)list;
    if (offset % 4 || offset < 8 || offset > size - header) return NULL;
    if (list->numPackets) {
        if (current->wordCount > (size - offset - header) / 4 || time < current->timeStamp) return NULL;
        offset += header + 4 * current->wordCount;
    } else if (offset != 8) return NULL;
    if (size - offset < header + count * 4) return NULL;
    unsigned char *bytes = (unsigned char *)list + offset;
    MIDIEventPacket *next = (MIDIEventPacket *)bytes;
    __builtin_memmove(bytes + header, words, count * 4);
    next->wordCount = (unsigned)count;
    next->timeStamp = time;
    ++list->numPackets;
    return next;
}

// Same-process sources and destinations. Snapshot recipients before calls so
// a receiver can disconnect itself without invalidating the traversal.
enum { Client, Input, Output, Source, Destination, Link };
enum { BadClient=-10830, BadPort=-10831, WrongEndpoint=-10832, NoConnection=-10833,
       UnknownEndpoint=-10834, BadArgument=-50, NoMemory=-108 };
@interface NSObject (Class)
+ (Class)class;
@end
@interface GuestMIDIEndpoint : NSObject
@property unsigned key, owner;
@property int kind, format;
@property(copy) NSString *name;
@property(copy) MIDIReceiveBlock receive;
@property(copy) MIDINotifyBlock notify;
@property(strong) GuestMIDIEndpoint *port, *source;
@property void *context;
@end
@implementation GuestMIDIEndpoint
@end
@interface NSMutableArray : NSObject
- (unsigned long)count;
- (GuestMIDIEndpoint *)objectAtIndexedSubscript:(unsigned long)i;
- (void)addObject:(GuestMIDIEndpoint *)value;
- (void)removeObjectAtIndex:(unsigned long)i;
@end
static NSMutableArray *registry;
static unsigned serial;
static GuestMIDIEndpoint *lookup(unsigned key, int kind) {
    for (unsigned long i=0; i<registry.count; ++i) {
        GuestMIDIEndpoint *e = registry[i];
        if (e.key == key && e.kind == kind) return e;
    }
    return 0;
}
static int create(unsigned owner, NSString *name, int kind, int format, unsigned *out,
                  MIDIReceiveBlock receive, MIDINotifyBlock notify) {
    if (!out) return BadArgument;
    *out = 0;
    if (!name || (kind != Client && kind != Output && format != 1 && format != 2) ||
        ((kind == Input || kind == Destination) && !receive)) return BadArgument;
    @synchronized([GuestMIDIEndpoint class]) {
        if (!registry) registry = [NSMutableArray new];
        if (kind != Client && !lookup(owner, Client)) return BadClient;
        GuestMIDIEndpoint *entry = [GuestMIDIEndpoint new];
        if (!registry || !entry || serial == UINT32_MAX) return NoMemory;
        entry.key = ++serial;
        entry.owner = kind == Client ? entry.key : owner;
        entry.name = name;
        entry.kind = kind;
        entry.format = format;
        entry.receive = receive;
        entry.notify = notify;
        [registry addObject:entry];
        *out = entry.key;
        return 0;
    }
}
int MIDIClientCreateWithBlock(NSString *name, unsigned *out, MIDINotifyBlock notify) {
    return create(0, name, Client, 0, out, 0, notify);
}
int MIDIInputPortCreateWithProtocol(unsigned owner, NSString *name, int format, unsigned *out, MIDIReceiveBlock receive) {
    return create(owner, name, Input, format, out, receive, 0);
}
int MIDIOutputPortCreate(unsigned owner, NSString *name, unsigned *out) {
    return create(owner, name, Output, 0, out, 0, 0);
}
int MIDISourceCreateWithProtocol(unsigned owner, NSString *name, int format, unsigned *out) {
    return create(owner, name, Source, format, out, 0, 0);
}
int MIDIDestinationCreateWithProtocol(unsigned owner, NSString *name, int format, unsigned *out, MIDIReceiveBlock receive) {
    return create(owner, name, Destination, format, out, receive, 0);
}
static int connectSource(unsigned port, unsigned source, void *context, int add) {
    @synchronized([GuestMIDIEndpoint class]) {
        GuestMIDIEndpoint *input = lookup(port,Input), *src = lookup(source,Source);
        if (!input) return BadPort;
        if (!src) return UnknownEndpoint;
        if (src.format != input.format) return WrongEndpoint;
        for (unsigned long i=0; i<registry.count; ++i) {
            GuestMIDIEndpoint *e = registry[i];
            if (e.port != input || e.source != src) continue;
            if (add) return BadArgument;
            [registry removeObjectAtIndex:i];
            return 0;
        }
        if (!add) return NoConnection;
        GuestMIDIEndpoint *link = [GuestMIDIEndpoint new];
        link.kind = Link;
        link.port = input;
        link.source = src;
        link.context = context;
        [registry addObject:link];
        return 0;
    }
}
int MIDIPortConnectSource(unsigned port, unsigned source, void *context) {
    return connectSource(port, source, context, 1);
}
int MIDIPortDisconnectSource(unsigned port, unsigned source) {
    return connectSource(port, source, NULL, 0);
}
int MIDISendEventList(unsigned port, unsigned dest, const MIDIEventList *list) {
    if (!list) return BadArgument;
    GuestMIDIEndpoint *receiver;
    @synchronized([GuestMIDIEndpoint class]) {
        if (!lookup(port, Output)) return BadPort;
        receiver = lookup(dest, Destination);
        if (!receiver) return UnknownEndpoint;
        if (receiver.format != list->protocol) return WrongEndpoint;
    }
    receiver.receive(list, NULL);
    return 0;
}
int MIDIReceivedEventList(unsigned source, const MIDIEventList *list) {
    if (!list) return BadArgument;
    NSMutableArray *links = [NSMutableArray new];
    @synchronized([GuestMIDIEndpoint class]) {
        GuestMIDIEndpoint *src = lookup(source,Source);
        if (!src) return UnknownEndpoint;
        if (src.format != list->protocol) return WrongEndpoint;
        for (unsigned long i=0; i<registry.count; ++i)
            if (registry[i].source == src) [links addObject:registry[i]];
    }
    for (unsigned long i=0; i<links.count; ++i) {
        GuestMIDIEndpoint *link = links[i];
        link.port.receive(list, link.context);
    }
    return 0;
}
static int dispose(unsigned key, int kind, int alternate, int error) {
    @synchronized([GuestMIDIEndpoint class]) {
        GuestMIDIEndpoint *object = lookup(key,kind) ?: lookup(key,alternate);
        if (!object) return error;
        for (unsigned long i=registry.count; i>0; --i) {
            GuestMIDIEndpoint *e = registry[i-1];
            if (e == object || e.source == object || e.port == object ||
                (kind == Client && (e.owner == key || e.source.owner == key || e.port.owner == key)))
                [registry removeObjectAtIndex:i-1];
        }
        return 0;
    }
}
int MIDIClientDispose(unsigned key) { return dispose(key,Client,Client,BadClient); }
int MIDIPortDispose(unsigned key) { return dispose(key,Input,Output,BadPort); }
int MIDIEndpointDispose(unsigned key) { return dispose(key,Source,Destination,UnknownEndpoint); }
