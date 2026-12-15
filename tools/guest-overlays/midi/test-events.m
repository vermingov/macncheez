// SPDX-License-Identifier: GPL-3.0-or-later
#import "Events.h"
extern int puts(const char *);
int main(void) {
    @autoreleasepool {
        MIDIEventList events;
        MIDIEventPacket *p = MIDIEventListInit(&events, 2);
        unsigned data[2] = {0x40903C00, 0x7fff0000};
        if (events.protocol != 2 || events.numPackets || p != events.packet) return 1;
        if (MIDIEventListAdd(&events, 27, p, 10, 2, data) || events.numPackets) return 2;
        p = MIDIEventListAdd(&events, 28, p, 10, 2, data);
        if (!p || p->wordCount != 2 || p->words[1] != data[1] || p->timeStamp != 10) return 3;
        data[0] = 0x40803C00;
        MIDIEventPacket *q = MIDIEventListAdd(&events, sizeof(events), p, 12, 2, data);
        if (!q || q->words[0] != data[0] || events.numPackets != 2 ||
            (char *)q - (char *)p != 20 || MIDIEventListAdd(&events, sizeof(events), q, 11, 2, data)) return 4;
        unsigned client, output, destination, input, source;
        if (MIDIClientCreateWithBlock(@"client", &client, 0) || !client ||
            MIDIOutputPortCreate(client, @"out", &output) ||
            MIDISourceCreateWithProtocol(client, @"source", 2, &source)) return 5;
        __block unsigned received = 0;
        MIDIReceiveBlock callback = ^(const MIDIEventList *list, void *context) {
            if (list->numPackets == 2 && list->packet[0].words[0] == 0x40903C00)
                received += context ? 10 : 1;
        };
        if (MIDIDestinationCreateWithProtocol(client, @"destination", 2, &destination, callback) ||
            MIDIInputPortCreateWithProtocol(client, @"in", 2, &input, callback) ||
            MIDIPortConnectSource(input, source, &events)) return 6;
        if (MIDISendEventList(output, destination, &events) || MIDIReceivedEventList(source, &events) ||
            received != 11) return 7;
        if (MIDIPortDisconnectSource(input, source) || MIDIReceivedEventList(source, &events) ||
            received != 11) return 8;
        if (MIDIPortDispose(input) || MIDIEndpointDispose(destination) ||
            !MIDISendEventList(output, destination, &events)) return 9;
        if (MIDIClientDispose(client) || !MIDIReceivedEventList(source, &events) ||
            !MIDIPortDispose(output)) return 10;
        puts("CoreMIDI packet bounds, timestamp order, two local UMP routes and disposal passed");
    }
}
