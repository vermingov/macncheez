// SPDX-License-Identifier: GPL-3.0-or-later
// Build without ARC and link AppKit, Foundation and QuickLookUI.
#import <QuickLookUI/QLPreviewPanel.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>

@interface NSMenuItem (QuickLookTest)
+ (NSMenuItem *)standardQuickLookMenuItem;
- (void)setDelegate:(id)delegate;
- (id)delegate;
- (void)setPreviewStyle:(NSInteger)style;
- (NSInteger)previewStyle;
- (void)close;
@end

@interface PreviewSource : NSObject {
    @public unsigned closed;
}
@end
@implementation PreviewSource
- (id)menuItem:(NSMenuItem *)menu previewItemAtPoint:(NSPoint)point {
    return [NSURL fileURLWithPath:@"/dev/null"];
}
- (void)menuItemDidClose:(NSMenuItem *)item {
    closed++;
    [item close];
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        void *library = dlopen("/System/Library/Frameworks/Quartz.framework/Frameworks/QuickLookUI.framework/QuickLookUI", RTLD_NOW);
        assert(library);
        Class cls = NSClassFromString(@"QLPreviewMenuItem");
        assert(cls);
        NSMenuItem *menu = [NSMenuItem standardQuickLookMenuItem];
        assert([menu isKindOfClass:cls]);
        [menu close];
        assert(![QLPreviewPanel sharedPreviewPanelExists]);
        PreviewSource *source = [PreviewSource new];
        [menu setDelegate:source];
        [menu setPreviewStyle:1];
        assert([menu delegate] == source && [menu previewStyle] == 1);
        [NSApp sendAction:menu.action to:menu.target from:menu];
        assert([QLPreviewPanel sharedPreviewPanel].dataSource == (id)menu);
        assert([[QLPreviewPanel sharedPreviewPanel] currentPreviewItem]);
        [menu close];
        [menu close];
        assert(![QLPreviewPanel sharedPreviewPanel].dataSource && source->closed == 1);
        [menu setDelegate:nil];
        [source release];
        dlclose(library);
        puts("PASS Quick Look menu");
    }
}
