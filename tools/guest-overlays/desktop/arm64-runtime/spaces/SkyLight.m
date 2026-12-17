// SPDX-License-Identifier: GPL-3.0-or-later
#import "Spaces.h"
#import <CoreGraphics/CGSServerSPI.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreGraphics/CGSConnection.h>
#import <CoreGraphics/CGSScreen.h>
#import <CoreGraphics/CGSWindow.h>
#import <CoreGraphics/CoreGraphicsPrivate.h>

// QUIRK: the observable managed display layout and Space types (desktop 0,
// fullscreen 4) follow independent macOS 26 reports, not an Apple contract.
// https://github.com/michaeltorbert/spaces-manager
// https://github.com/cehbz/spacekit/blob/main/macos-spaces-research.md
// check-spaces.m checks ID, type, window membership and snapshot consistency.
// MacnCheez has a single regular desktop per guest display. Give fullscreen
// windows a separate 64-bit range so the desktop survives a fullscreen cycle.
static NSDictionary *spaceRecord(uint32_t display, uint32_t window) {
    uint64_t sid = window ? (UINT64_C(1) << 32) | window : display;
    NSString *uuid = [NSString stringWithFormat:@"1441568B-4832-8214-A2D0-%04X%08X",
                      window ? 2 : 1, window ?: display];
    return @{@"id64": @(sid), @"ManagedSpaceID": @(sid), @"uuid": uuid,
             @"type": @(window ? 4 : 0)};
}

static NSString *displayString(uint32_t display) {
    CFUUIDRef uuid = CGDisplayCreateUUIDFromDisplayID(display);
    if (!uuid) return nil;
    NSString *result = (NSString *)CFUUIDCreateString(NULL, uuid);
    CFRelease(uuid);
    return [result autorelease];
}

static uint32_t displayForRect(NSArray *screens, CGRect rect) {
    double best = 0;
    uint32_t display = 0;
    for (CGSScreen *screen in screens) {
        if (!screen.displayID) continue;
        CGRect overlap = CGRectIntersection(screen.bounds, rect);
        if (CGRectIsEmpty(overlap)) continue;
        double area = overlap.size.width * overlap.size.height;
        if (area > best) {
            best = area;
            display = screen.displayID;
        }
    }
    return display;
}

static uint32_t owningDisplay(NSArray *screens, NSDictionary *bounds) {
    if (!bounds[@"X"] || !bounds[@"Y"] || !bounds[@"Width"] || !bounds[@"Height"])
        return 0;
    CGRect rect;
    if (!CGRectMakeWithDictionaryRepresentation((CFDictionaryRef)bounds, &rect))
        return 0;
    return displayForRect(screens, rect);
}

// Use a fresh view of the connection. Backend window numbers are meaningful
// only within that connection. Never query host titles or other desktops.
static NSArray *snapshot(uint32_t cid, NSMutableDictionary *membership, NSUInteger *active) {
    CGSConnection *connection = _CGSConnectionForID(cid);
    if (!connection) return nil;
    NSArray *screens = [[connection createScreens] autorelease];
    NSMutableArray *result = [NSMutableArray array];
    NSMutableDictionary *indices = [NSMutableDictionary dictionary];
    NSMutableDictionary *byDisplay = [NSMutableDictionary dictionary];
    for (CGSScreen *screen in screens) {
        NSNumber *did = @(screen.displayID);
        if (!screen.displayID || byDisplay[did]) continue;
        indices[did] = @(indices.count);
        byDisplay[did] = [NSMutableArray arrayWithObject:spaceRecord(screen.displayID, 0)];
    }
    if (!indices.count) return @[];
    BOOL foundActive = NO;
    NSArray *windows = [[connection copyWindowDescriptions] autorelease];
    for (NSDictionary *info in windows) {
        NSNumber *wid = info[(NSString *)kCGWindowNumber];
        if (!wid.unsignedIntValue) continue;
        uint32_t display = owningDisplay(screens, info[(NSString *)kCGWindowBounds]);
        NSMutableArray *spaces = byDisplay[@(display)];
        if (!spaces) continue;
        BOOL visible = [info[(NSString *)kCGWindowIsOnscreen] boolValue];
        BOOL normal = [info[(NSString *)kCGWindowLayer] intValue] == 0;
        if (active && !foundActive && visible && normal) {
            *active = [indices[@(display)] unsignedIntegerValue];
            foundActive = YES;
        }
        NSDictionary *space = spaces[0];
        if (visible && [[connection windowForId:wid.unsignedIntValue] toplevelIsFullscreen]) {
            space = spaceRecord(display, wid.unsignedIntValue);
            [spaces addObject:space];
        }
        if (membership) membership[wid] = space[@"id64"];
    }
    for (CGSScreen *screen in screens) {
        NSArray *spaces = byDisplay[@(screen.displayID)];
        if (!spaces) continue;
        NSString *identifier = displayString(screen.displayID);
        if (!identifier) return nil;
        [result addObject:@{@"Display Identifier": identifier,
                            @"Current Space": spaces[spaces.count > 1 ? 1 : 0],
                            @"Spaces": [NSArray arrayWithArray:spaces]}];
        [byDisplay removeObjectForKey:@(screen.displayID)];
    }
    return [NSArray arrayWithArray:result];
}

// QUIRK: SkyLight and the legacy CGS queries refer to the same connection,
// display identifiers and Space numbers. See check-spaces.m for parity tests.
// https://github.com/asmvik/yabai/blob/master/src/misc/extern.h
// https://github.com/lwouis/alt-tab-macos/issues/122
uint32_t SLSMainConnectionID(void) {
    return CGSMainConnectionID();
}

// Use the same backend coordinates for window bounds and display selection.
// https://github.com/asmvik/yabai/blob/master/src/window.c
// https://github.com/saragordic/window-sweaters/blob/main/src/border.c
CGError SLSGetWindowBounds(uint32_t cid, uint32_t wid, CGRect *bounds) {
    return CGSGetWindowBounds(cid, wid, bounds);
}

CFStringRef SLSCopyBestManagedDisplayForRect(uint32_t cid, CGRect rect) {
    @autoreleasepool {
        NSArray *screens = [[_CGSConnectionForID(cid) createScreens] autorelease];
        return (CFStringRef)[displayString(displayForRect(screens, rect)) copy];
    }
}

CFStringRef SLSCopyBestManagedDisplayForPoint(uint32_t cid, CGPoint point) {
    @autoreleasepool {
        NSArray *screens = [[_CGSConnectionForID(cid) createScreens] autorelease];
        for (CGSScreen *screen in screens)
            if (screen.displayID && CGRectContainsPoint(screen.bounds, point))
                return (CFStringRef)[displayString(screen.displayID) copy];
        return NULL;
    }
}

CFArrayRef SLSCopyManagedDisplays(uint32_t cid) {
    @autoreleasepool {
        NSArray *displays = snapshot(cid, nil, NULL);
        if (!displays) return NULL;
        NSMutableArray *identifiers = [NSMutableArray arrayWithCapacity:displays.count];
        for (NSDictionary *display in displays)
            [identifiers addObject:display[@"Display Identifier"]];
        return (CFArrayRef)[identifiers copy];
    }
}

uint64_t SLSManagedDisplayGetCurrentSpace(uint32_t cid, CFStringRef identifier) {
    @autoreleasepool {
        if (!identifier || CFGetTypeID(identifier) != CFStringGetTypeID()) return 0;
        for (NSDictionary *display in snapshot(cid, nil, NULL))
            if ([display[@"Display Identifier"] isEqual:(NSString *)identifier])
                return [display[@"Current Space"][@"id64"] unsignedLongLongValue];
        return 0;
    }
}

static NSDictionary *activeDisplay(uint32_t cid) {
    NSUInteger active = 0;
    NSArray *displays = snapshot(cid, nil, &active);
    return active < displays.count ? displays[active] : nil;
}

CFArrayRef SLSCopyManagedDisplaySpaces(uint32_t cid) {
    @autoreleasepool {
        return (CFArrayRef)[snapshot(cid, nil, NULL) retain];
    }
}

CFStringRef SLSCopyActiveMenuBarDisplayIdentifier(uint32_t cid) {
    @autoreleasepool {
        return (CFStringRef)[activeDisplay(cid)[@"Display Identifier"] copy];
    }
}

uint64_t SLSGetActiveSpace(uint32_t cid) {
    @autoreleasepool {
        return [activeDisplay(cid)[@"Current Space"][@"id64"] unsignedLongLongValue];
    }
}

static CFStringRef copyDisplayForSpace(NSArray *displays, uint64_t sid) {
    if (!sid) return NULL;
    for (NSDictionary *display in displays)
        for (NSDictionary *space in display[@"Spaces"])
            if ([space[@"id64"] unsignedLongLongValue] == sid)
                return (CFStringRef)[display[@"Display Identifier"] copy];
    return NULL;
}

CFStringRef SLSCopyManagedDisplayForSpace(uint32_t cid, uint64_t sid) {
    @autoreleasepool {
        return copyDisplayForSpace(snapshot(cid, nil, NULL), sid);
    }
}

CFStringRef SLSCopyManagedDisplayForWindow(uint32_t cid, uint32_t wid) {
    @autoreleasepool {
        NSMutableDictionary *membership = [NSMutableDictionary dictionary];
        NSArray *displays = snapshot(cid, membership, NULL);
        return copyDisplayForSpace(displays, [membership[@(wid)] unsignedLongLongValue]);
    }
}

int32_t SLSSpaceGetType(uint32_t cid, uint64_t sid) {
    @autoreleasepool {
        for (NSDictionary *display in snapshot(cid, nil, NULL))
            for (NSDictionary *space in display[@"Spaces"])
                if ([space[@"id64"] unsignedLongLongValue] == sid)
                    return [space[@"type"] intValue];
        return -1;
    }
}

// The guest reports only user desktops and app fullscreen spaces.
// https://github.com/NUIKit/CGSInternal/blob/master/CGSSpace.h
static CFArrayRef copySpaceIDs(NSArray *displays, uint32_t mask, NSSet *wanted) {
    if (!displays) return NULL;
    NSMutableArray *ids = [NSMutableArray array];
    for (NSDictionary *display in displays) {
        for (NSDictionary *space in display[@"Spaces"]) {
            BOOL current = [space[@"id64"] isEqual:display[@"Current Space"][@"id64"]];
            if ((mask & (current ? 1 : 2)) && (!wanted || [wanted containsObject:space[@"id64"]]))
                [ids addObject:space[@"id64"]];
        }
    }
    return (CFArrayRef)[ids copy];
}

CFArrayRef SLSCopySpaces(uint32_t cid, uint32_t mask) {
    @autoreleasepool {
        return copySpaceIDs(snapshot(cid, nil, NULL), mask, nil);
    }
}

// QUIRK: take an array of boxed window numbers, not raw pointers as in
// CGWindowListCreate. Observed by AltTab and Hammerspoon. check-spaces.m
// exercises repeated IDs, inactive desktops and mask 7 (all spaces).
// https://github.com/lwouis/alt-tab-macos/issues/447
// https://github.com/Hammerspoon/hammerspoon/blob/master/extensions/spaces/libspaces.m
CFArrayRef SLSCopySpacesForWindows(uint32_t cid, uint32_t mask, CFArrayRef windows) {
    @autoreleasepool {
        if (!windows || CFGetTypeID(windows) != CFArrayGetTypeID()) return NULL;
        NSMutableDictionary *membership = [NSMutableDictionary dictionary];
        NSArray *displays = snapshot(cid, membership, NULL);
        if (!displays) return NULL;
        NSMutableSet *wanted = [NSMutableSet set];
        for (id wid in (NSArray *)windows) {
            if (![wid isKindOfClass:[NSNumber class]]) continue;
            NSNumber *sid = membership[wid];
            if (sid) [wanted addObject:sid];
        }
        return copySpaceIDs(displays, mask, wanted);
    }
}
