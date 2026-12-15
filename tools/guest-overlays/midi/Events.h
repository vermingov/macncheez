// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../FoundationABI.h"
#pragma pack(push,4)
typedef struct {
    unsigned long long timeStamp;
    unsigned wordCount;
    unsigned words[64];
} MIDIEventPacket;
typedef struct {
    int protocol;
    unsigned numPackets;
    MIDIEventPacket packet[1];
} MIDIEventList;
#pragma pack(pop)
typedef void (^MIDIReceiveBlock)(const MIDIEventList *, void *);
typedef void (^MIDINotifyBlock)(const void *);
extern MIDIEventPacket *MIDIEventListInit(MIDIEventList *, int);
extern MIDIEventPacket *MIDIEventListAdd(MIDIEventList *, unsigned long, MIDIEventPacket *,
                                        unsigned long long, unsigned long, const unsigned *);
extern int MIDIClientCreateWithBlock(NSString *, unsigned *, MIDINotifyBlock);
extern int MIDIClientDispose(unsigned);
extern int MIDIOutputPortCreate(unsigned, NSString *, unsigned *);
extern int MIDIInputPortCreateWithProtocol(unsigned, NSString *, int, unsigned *, MIDIReceiveBlock);
extern int MIDIDestinationCreateWithProtocol(unsigned, NSString *, int, unsigned *, MIDIReceiveBlock);
extern int MIDISourceCreateWithProtocol(unsigned, NSString *, int, unsigned *);
extern int MIDIPortConnectSource(unsigned, unsigned, void *);
extern int MIDIPortDisconnectSource(unsigned, unsigned);
extern int MIDISendEventList(unsigned, unsigned, const MIDIEventList *);
extern int MIDIReceivedEventList(unsigned, const MIDIEventList *);
extern int MIDIEndpointDispose(unsigned);
extern int MIDIPortDispose(unsigned);
