// SPDX-License-Identifier: GPL-3.0-or-later
#import <AppKit/AppKit.h>

static NSTextField *field(NSView *view, NSString *value, NSRect rect, int size, BOOL editable) {
    NSTextField *text = [[[NSTextField alloc] initWithFrame:rect] autorelease];
    [text setBezeled:editable];
    [text setEditable:editable];
    [text setSelectable:YES];
    [text setDrawsBackground:editable];
    [text setStringValue:value];
    [text setFont:[NSFont systemFontOfSize:size]];
    [view addSubview:text];
    return text;
}

static NSButton *button(NSView *view, id target, NSString *title, NSRect rect) {
    NSButton *item = [[[NSButton alloc] initWithFrame:rect] autorelease];
    [item setTitle:title];
    [item setBezelStyle:NSBezelStyleRegularSquare];
    [item setFont:[NSFont systemFontOfSize:17]];
    [item setTarget:target];
    [item setAction:@selector(press:)];
    [view addSubview:item];
    return item;
}

@interface Utility : NSObject <NSWindowDelegate>
- (void)populate:(NSView *)view;
- (void)press:(NSButton *)sender;
@end
@implementation Utility
- (void)populate:(NSView *)view {}
- (void)press:(NSButton *)sender {}
- (void)windowWillClose:(NSNotification *)note { [NSApp terminate:nil]; }
@end

static int runUtility(Utility *controller, NSString *title, int width, int height) {
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,width,height)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable
        backing:NSBackingStoreBuffered defer:NO];
    [window setTitle:title];
    [window setDelegate:controller];
    [controller populate:[window contentView]];
    [window center];
    [window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [NSApp run];
    return 0;
}
