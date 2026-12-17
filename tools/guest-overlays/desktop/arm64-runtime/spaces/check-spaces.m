// SPDX-License-Identifier: GPL-3.0-or-later
#import "Spaces.h"
#import <CoreGraphics/CoreGraphics.h>
#import <CoreGraphics/CGSConnection.h>
#import <CoreGraphics/CGSScreen.h>
#import <CoreGraphics/CGSServerSPI.h>
#import <CoreGraphics/CoreGraphicsPrivate.h>
#include <stdio.h>
#include <errno.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include <stdlib.h>

#define CHECK(test) do { if (!(test)) { fprintf(stderr, "Failed at line %d\n", __LINE__); return 1; } } while (0)

static NSArray *windowSpaces(uint32_t cid, uint32_t mask, NSArray *windows) {
    return [(NSArray *)CGSCopySpacesForWindows(cid, mask, (CFArrayRef)windows) autorelease];
}

static BOOL matchesDisplay(NSString *string, uint32_t did) {
    if (!string) return NO;
    CFUUIDRef id = CFUUIDCreateFromString(NULL, (CFStringRef)string);
    if (!id) return NO;
    BOOL ok = CGDisplayGetDisplayIDFromUUID(id) == did;
    CFRelease(id);
    return ok;
}

#ifdef FIXTURE
// A second display to the left of the primary, with a window spanning
// the seam. The first window occupies more of the secondary display.
@interface TestConnection : NSObject
@property(nonatomic) BOOL fullscreen;
@end

@implementation TestConnection
- (NSArray *)createScreens {
    CGSScreen *main = [[[CGSScreen alloc] init] autorelease];
    main.displayID = 5;
    main.bounds = CGRectMake(0, 0, 1024, 768);
    CGSScreen *other = [[[CGSScreen alloc] init] autorelease];
    other.displayID = 17;
    other.bounds = CGRectMake(-800, 0, 800, 600);
    return [[NSArray alloc] initWithObjects:main, other, nil];
}
- (NSArray *)copyWindowDescriptions {
    NSDictionary *normal = @{@"X": @20, @"Y": @20, @"Width": @100, @"Height": @100};
    NSDictionary *span = @{@"X": @(-200), @"Y": @100, @"Width": @250, @"Height": @120};
    return [@[
        @{(NSString *)kCGWindowNumber: @42, (NSString *)kCGWindowBounds: span,
          (NSString *)kCGWindowIsOnscreen: @YES},
        @{(NSString *)kCGWindowNumber: @43, (NSString *)kCGWindowBounds: normal,
          (NSString *)kCGWindowIsOnscreen: @YES},
        @{(NSString *)kCGWindowNumber: @44, (NSString *)kCGWindowBounds: span,
          (NSString *)kCGWindowIsOnscreen: @NO}
    ] copy];
}
- (id)windowForId:(uint32_t)wid { return wid == 42 ? self : nil; }
- (BOOL)toplevelIsFullscreen { return _fullscreen; }
@end

static TestConnection *fixture;
CGSConnection *testConnection(uint32_t cid) {
    return cid == 11 ? (CGSConnection *)fixture : nil;
}

static int verifySpaces(void) {
    fixture = [TestConnection new];
    NSArray *first = [(NSArray *)CGSCopyManagedDisplaySpaces(11) autorelease];
    CHECK(first.count == 2);
    CHECK(matchesDisplay(first[0][@"Display Identifier"], 5));
    CHECK(matchesDisplay(first[1][@"Display Identifier"], 17));
    NSString *active = [(NSString *)CGSCopyActiveMenuBarDisplayIdentifier(11) autorelease];
    CHECK([active isEqual:first[1][@"Display Identifier"]]);
    CGRect span = CGRectMake(-200, 100, 250, 120);
    CHECK([[(NSString *)SLSCopyBestManagedDisplayForRect(11, span) autorelease] isEqual:active]);
    CHECK([[(NSString *)SLSCopyBestManagedDisplayForPoint(11, CGPointMake(-1, 200)) autorelease]
           isEqual:active]);
    CHECK([[(NSString *)SLSCopyBestManagedDisplayForPoint(11, CGPointMake(0, 200)) autorelease]
           isEqual:first[0][@"Display Identifier"]]);
    CHECK(!SLSCopyBestManagedDisplayForPoint(11, CGPointMake(-801, 0)));
    CHECK(!SLSCopyBestManagedDisplayForRect(11, CGRectZero));
    uint64_t before = CGSGetActiveSpace(11);
    CHECK(before && CGSSpaceGetType(11, before) == 0);
    fixture.fullscreen = YES;
    uint64_t after = CGSGetActiveSpace(11);
    CHECK(after > UINT32_MAX && CGSSpaceGetType(11, after) == 4);
    CHECK([first[1][@"Spaces"] count] == 1);
    CHECK(SLSManagedDisplayGetCurrentSpace(11, (CFStringRef)active) == after);
    CHECK(SLSManagedDisplayGetCurrentSpace(11, CFSTR("missing")) == 0);
    CHECK(SLSManagedDisplayGetCurrentSpace(11, NULL) == 0);
    CHECK([[(NSString *)SLSCopyManagedDisplayForWindow(11, 42) autorelease] isEqual:active]);
    CHECK(!SLSCopyManagedDisplayForWindow(11, 999));
    NSArray *all = [(NSArray *)CGSCopySpaces(11, 7) autorelease];
    CHECK(all.count == 3 && [all containsObject:@(before)] && [all containsObject:@(after)]);
    CHECK([[(NSArray *)SLSCopySpaces(11, 6) autorelease] isEqual:@[@(before)]]);
    CHECK([[(NSArray *)SLSCopySpaces(11, 5) autorelease] count] == 2);
    NSString *screen = [(NSString *)CGSCopyManagedDisplayForSpace(11, after) autorelease];
    CHECK([screen isEqual:active]);
    NSArray *ids = @[@42, @42, @43, @44, @999, @"not a number"];
    CHECK(windowSpaces(11, 7, ids).count == 3);
    CHECK(windowSpaces(11, 5, ids).count == 2);
    CHECK([windowSpaces(11, 6, ids) isEqual:@[@(before)]]);
    CHECK([windowSpaces(11, 7, @[@42]) isEqual:@[@(after)]]);
    CHECK(CGSCopySpacesForWindows(11, 7, NULL) == NULL);
    fixture.fullscreen = NO;
    CHECK(CGSSpaceGetType(11, after) == -1 && CGSGetActiveSpace(11) == before);
    CHECK(CGSCopyManagedDisplayForSpace(11, after) == NULL);
    [fixture release];
    fixture = nil;
    puts("PASS multiple displays, window membership, fullscreen and restoration");
    return 0;
}
#else
static int verifySpaces(void) {
    uint32_t cid = CGSMainConnectionID();
    CHECK(cid != 0 && SLSMainConnectionID() == cid);
    NSArray *displays = [(NSArray *)CGSCopyManagedDisplaySpaces(cid) autorelease];
    printf("Guest displays: %lu\n", (unsigned long)displays.count);
    CHECK(displays.count == 2);
    NSString *active = [(NSString *)CGSCopyActiveMenuBarDisplayIdentifier(cid) autorelease];
    CHECK(matchesDisplay(active, CGMainDisplayID()));
    uint64_t sid = CGSGetActiveSpace(cid);
    CHECK(sid && CGSSpaceGetType(cid, sid) == 0);
    CHECK([displays[0][@"Current Space"][@"ManagedSpaceID"] unsignedLongLongValue] == sid);
    CHECK([displays[0][@"Current Space"][@"uuid"] length] == 36);
    CHECK([[(NSString *)CGSCopyManagedDisplayForSpace(cid, sid) autorelease] isEqual:active]);

    CHECK([[(NSArray *)SLSCopyManagedDisplaySpaces(cid) autorelease] isEqual:displays]);
    CHECK([[(NSString *)SLSCopyActiveMenuBarDisplayIdentifier(cid) autorelease] isEqual:active]);
    CHECK(SLSGetActiveSpace(cid) == sid && SLSSpaceGetType(cid, sid) == 0);
    NSArray *identifiers = [(NSArray *)SLSCopyManagedDisplays(cid) autorelease];
    CHECK(identifiers.count == displays.count && [identifiers containsObject:active]);
    NSArray *current = [(NSArray *)CGSCopySpaces(cid, 5) autorelease];
    CHECK(current.count == displays.count);
    CHECK([current isEqual:[(NSArray *)SLSCopySpaces(cid, 5) autorelease]]);
    for (NSString *identifier in identifiers) {
        uint64_t space = SLSManagedDisplayGetCurrentSpace(cid, (CFStringRef)identifier);
        CHECK([current containsObject:@(space)]);
        CHECK([[(NSString *)SLSCopyManagedDisplayForSpace(cid, space) autorelease] isEqual:identifier]);
    }
    puts("PASS SkyLight and CoreGraphics display and space agreement");
    CGRect rect = CGRectMake(20, 20, 300, 180);
    CGSRegionRef region = NULL;
    CGSWindowID wid = 0;
    CHECK(!CGSNewRegionWithRect(&rect, &region));
    CHECK(!CGSNewWindow(cid, 0, 0, 0, region, &wid) && wid);
    CGSReleaseRegion(region);
    CGRect direct, bridged;
    CHECK(!CGSGetWindowBounds(cid, wid, &direct));
    CHECK(!SLSGetWindowBounds(cid, wid, &bridged) && CGRectEqualToRect(direct, bridged));
    CHECK([[(NSString *)SLSCopyBestManagedDisplayForRect(cid, bridged) autorelease] isEqual:active]);
    CHECK([windowSpaces(cid, 7, @[@(wid)]) isEqual:@[@(sid)]]);
    CHECK([[(NSString *)SLSCopyManagedDisplayForWindow(cid, wid) autorelease] isEqual:active]);
    CHECK([[(NSArray *)SLSCopySpacesForWindows(cid, 7, (CFArrayRef)@[@(wid)]) autorelease]
           isEqual:@[@(sid)]]);
    CHECK(!CGSReleaseWindow(cid, wid));
    CHECK(!SLSCopyManagedDisplayForWindow(cid, wid));
    CHECK(windowSpaces(cid, 7, @[@(wid)]).count == 0);
    puts("PASS real display identity and new/released CoreGraphics window");

    uint32_t bits = 1;
    CGSGetBackgroundEventMask(cid, &bits);
    CHECK(!bits);
    CHECK(!CGSSetBackgroundEventMask(cid, 0x81000011));
    CGSGetBackgroundEventMask(cid, &bits);
    CHECK(bits == 0x81000011);
    CHECK(CGSSetBackgroundEventMask(0, 1) != 0);
    CGSConnectionID other = 0;
    CHECK(!CGSNewConnection(NULL, &other) && other && other != cid);
    CGSGetBackgroundEventMask(other, &bits);
    CHECK(!bits);
    CHECK(!CGSSetBackgroundEventMask(other, 31));
#ifdef MC_EXPERIMENTAL_GESTURE_MASK
    extern _Bool CGPreflightListenEventAccess(void);
    CHECK(!CGPreflightListenEventAccess());
    CHECK(!CGSSetGestureEventSubmask(cid, 0x401));
    CGSGetGestureEventSubmask(cid, &bits);
    CHECK(bits == 0x401);
    CGSGetGestureEventSubmask(other, &bits);
    CHECK(!bits);
    CGSGetBackgroundEventMask(cid, &bits);
    CHECK(bits == 0x81000011);
    CHECK(CGSSetGestureEventSubmask(0, 2) != 0);
    CHECK(!CGSSetGestureEventSubmask(cid, 0));
    CGSGetGestureEventSubmask(cid, &bits);
    CHECK(!bits && !CGPreflightListenEventAccess());
    puts("PASS isolated gesture mask and unchanged input permission");
#endif
    CGSGetBackgroundEventMask(other, &bits);
    CHECK(bits == 31);
    CHECK(!CGSReleaseConnection(other));
    CHECK(CGSSetBackgroundEventMask(other, 1) != 0);
    CHECK(!CGSSetBackgroundEventMask(cid, 0));
    CGSGetBackgroundEventMask(cid, &bits);
    CHECK(!bits);
    puts("PASS independent connections, mask set, read, reject and clear");
    uint16_t key, code;
    CGSModifierFlags modifiers;
    CHECK(!CGSGetSymbolicHotKeyValue(64, &key, &code, &modifiers));
    CHECK(key == 32 && code == 49 && modifiers == 0x100000);
    CHECK(CGSIsSymbolicHotKeyEnabled(64));
    CHECK(!CGSSetSymbolicHotKeyEnabled(64, false));
    CHECK(!CGSIsSymbolicHotKeyEnabled(64));
    return 0;
}

// Exercise the guest file operations used by CoreFoundation preference saves.
// Use a private directory and check that failure preserves the destination.
static int checkReplacement(void) {
    char dir[] = "/tmp/mnc-space.XXXXXX";
    CHECK(mkdtemp(dir));
    char pref[64], save[64], missing[64];
    snprintf(pref, sizeof(pref), "%s/pref", dir);
    snprintf(save, sizeof(save), "%s/save", dir);
    snprintf(missing, sizeof(missing), "%s/missing", dir);
    FILE *old = fopen(pref, "w");
    CHECK(old && fputs("old", old) >= 0 && !fclose(old));
    FILE *update = fopen(save, "w");
    CHECK(update && fputs("new", update) >= 0 && !fflush(update));
    CHECK(!fsync(fileno(update)) && !fclose(update));
    CHECK(fsync(-1) == -1 && errno == EBADF);
    CHECK(!chmod(save, 0600));
    CHECK(rename(missing, pref) == -1 && errno == ENOENT);
    FILE *read = fopen(pref, "r");
    CHECK(read && fgetc(read) == 'o' && !fclose(read));
    CHECK(!rename(save, pref));
    read = fopen(pref, "r");
    CHECK(read && fgetc(read) == 'n' && !fclose(read));
    struct stat status;
    CHECK(!stat(pref, &status) && (status.st_mode & 0777) == 0600);
    CHECK(!unlink(pref) && !rmdir(dir));
    puts("PASS atomic file replacement, failure handling and permissions");
    return 0;
}
#endif

int main(int argc, char **argv) {
    @autoreleasepool {
#ifndef FIXTURE
        if (argc == 2 && !strcmp(argv[1], "restore")) {
            CHECK(!CGSIsSymbolicHotKeyEnabled(64));
            CHECK(!CGSSetSymbolicHotKeyEnabled(64, true));
            CHECK(CGSIsSymbolicHotKeyEnabled(64));
            puts("PASS guest symbolic shortcut persisted across processes and restored");
            return 0;
        }
        CHECK(argc == 1 && !checkReplacement());
#endif
        CHECK(CFGetTypeID(kCGWindowBackingLocationVideoMemory) == CFStringGetTypeID());
        CHECK(!CFEqual(kCGWindowBackingLocationVideoMemory, kCGWindowMemoryUsage));
        CHECK(!CGSCopyManagedDisplaySpaces(0));
        CHECK(!CGSGetActiveSpace(0));
        CHECK(!CGSCopyActiveMenuBarDisplayIdentifier(0));
        CHECK(CGSSpaceGetType(0, 1) == -1);
        CHECK(!CGDisplayCreateUUIDFromDisplayID(0));
        CFUUIDRef foreign = CFUUIDCreate(NULL);
        CHECK(!CGDisplayGetDisplayIDFromUUID(foreign));
        CFRelease(foreign);
        return verifySpaces();
    }
}
