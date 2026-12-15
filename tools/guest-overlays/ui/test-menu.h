// SPDX-License-Identifier: GPL-3.0-or-later
#import "Panels.h"
#import "Drawing.h"
#import "Preferences.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
extern void *OAGGraphCreate(void);
extern void *OAGSubgraphCreate(void *);
extern _Bool OAGSubgraphIsValid(void *);
extern void OAGSubgraphRemoveObserver(void *, long);
extern void OAGSubgraphSetCurrent(void *);
extern void OAGSubgraphInvalidate(void *);
extern void OAGGraphInvalidate(void *);
extern void CFRelease(const void *);
static inline void withCommandGraph(void (^_Nonnull run)(void)) {
    void *graph = OAGGraphCreate();
    void *previous = OAGSubgraphGetCurrent();
    void *subgraph = OAGSubgraphCreate(graph);
    OAGSubgraphSetCurrent(subgraph);
    run();
    OAGSubgraphSetCurrent(previous);
    OAGSubgraphInvalidate(subgraph);
    OAGGraphInvalidate(graph);
    CFRelease(subgraph);
    CFRelease(graph);
}
static inline NSMenu *_Nonnull applicationMenu(void) {
    NSMenu *main = createSubmenu(@"Fixture");
    addMenuChild(main, @"View", createSubmenu(@"View"));
    addMenuChild(main, @"Window", createSubmenu(@"Window"));
    [[NSApplication sharedApplication] setMainMenu:main];
    return main;
}
static inline NSMenu *_Nonnull childMenu(NSMenu *_Nonnull menu, long index) {
    return [[menu itemAtIndex:index] submenu];
}
static inline void chooseCommand(NSMenu *_Nonnull menu, long index) {
    [menu performActionForItemAtIndex:index];
}
static inline long commandIndex(NSMenu *_Nonnull menu, NSString *_Nonnull name) {
    return [menu indexOfItemWithTitle:name];
}
static inline long commandCount(NSMenu *_Nonnull menu) { return [menu numberOfItems]; }
@interface NSBundle (TestStrings)
+ (instancetype)mainBundle;
- (NSString *)localizedStringForKey:(NSString *)key value:(NSString *)value
                            table:(NSString *)table localization:(NSString *)locale;
- (id)localizedAttributedStringForKey:(NSString *)key value:(NSString *)value
                                table:(NSString *)table localization:(NSString *)locale;
@end
@interface NSString (TestStrings)
- (signed char)isEqualToString:(NSString *)other;
@end
static inline _Bool checkStringFallback(void) {
    NSBundle *bundle = [NSBundle mainBundle];
    NSString *plain = [bundle localizedStringForKey:@"MissingTestKey"
        value:@"Fallback" table:@"MissingTestTable" localization:@"da"];
    NSAttributedString *rich = [bundle localizedAttributedStringForKey:@"MissingTestKey"
        value:@"Valg" table:@"MissingTestTable" localization:@"da"];
    return [plain isEqualToString:@"Fallback"] && [[rich string] isEqualToString:@"Valg"];
}
@interface NSApplication (MenuUpdate)
- (void)updateWindows;
@end
@interface NSStatusBar (StatusTest)
+ (signed char)_hasStatusItems;
@end
static inline _Bool hasStatusItems(void) { return [NSStatusBar _hasStatusItems]; }
static inline void refreshApplication(void) { [[NSApplication sharedApplication] updateWindows]; }
static inline NSMenu *_Nullable localMenu(NSView *_Nonnull root) {
    NSMenu *menu = [root menuForEvent:0];
    if (menu) return menu;
    for (long i = 0; i < childCount(root); ++i) {
        menu = localMenu(childAt(root, i));
        if (menu) return menu;
    }
    return 0;
}
