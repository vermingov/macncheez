// SPDX-License-Identifier: GPL-3.0-or-later
#import <AppKit/AppKit.h>
#import <WebKit/WKWebView.h>

extern void MCWebRegister(void);
extern void MCWebEdit(WKWebView *web, NSString *action);
static NSString *const appName = @"MacnCheez Web";
static const CGFloat barHeight = 52;

static BOOL webURL(NSURL *url) {
    NSString *scheme = [[url scheme] lowercaseString];
    return ([scheme isEqual:@"https"] || [scheme isEqual:@"http"]) && [[url host] length] &&
           ![url user] && ![url password];
}

// Only text submitted from the address field may become a search. In
// particular, never send an unsupported URL from another app to a search engine.
static NSURL *destination(NSString *text) {
    NSCharacterSet *spaces = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    text = [text stringByTrimmingCharactersInSet:spaces];
    if (![text length]) return nil;
    NSURL *url = [NSURL URLWithString:text];
    if (webURL(url)) return url;
    if ([text rangeOfCharacterFromSet:spaces].location == NSNotFound) {
        NSURL *candidate = [NSURL URLWithString:[@"https://" stringByAppendingString:text]];
        NSString *host = [[candidate host] lowercaseString];
        if (webURL(candidate) &&
            ([host isEqual:@"localhost"] || [host rangeOfString:@"."].location != NSNotFound ||
             [host rangeOfString:@":"].location != NSNotFound)) return candidate;
    }
    if ([url scheme] || [text rangeOfString:@"://"].location != NSNotFound) return nil;
    NSMutableString *query = [NSMutableString stringWithString:@"https://duckduckgo.com/?q="];
    NSData *utf8 = [text dataUsingEncoding:NSUTF8StringEncoding];
    const unsigned char *bytes = [utf8 bytes];
    for (NSUInteger i = 0; i < [utf8 length]; i++) {
        unsigned char c = bytes[i];
        if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9'))
            [query appendFormat:@"%c", c];
        else
            [query appendFormat:@"%%%02X", c];
    }
    return [NSURL URLWithString:query];
}

static void rounded(NSRect frame, CGFloat radius, NSColor *color) {
    [color setFill];
    [[NSBezierPath bezierPathWithRoundedRect:frame xRadius:radius yRadius:radius] fill];
}

// The window lends the field its editor. Its current text, future typing
// and insertion point all need the same foreground, including after a
// live appearance change while the user is editing.
static void styleEditor(NSText *editor, NSColor *color) {
    if (!editor || !color) return;
    if ([editor isKindOfClass:[NSTextView class]]) {
        NSTextView *view = (NSTextView *)editor;
        [view setInsertionPointColor:color];
        NSTextStorage *storage = [view textStorage];
        if ([storage length])
            [storage addAttribute:NSForegroundColorAttributeName value:color range:NSMakeRange(0, [storage length])];
        NSMutableDictionary *attributes = [NSMutableDictionary dictionaryWithDictionary:[view typingAttributes]];
        [attributes setObject:color forKey:NSForegroundColorAttributeName];
        [view setTypingAttributes:attributes];
    } else {
        [editor setTextColor:color];
    }
    [editor setNeedsDisplay:YES];
}

@interface WebAddressCell : NSTextFieldCell
@end
@implementation WebAddressCell
- (NSText *)setUpFieldEditorAttributes:(NSText *)editor {
    editor = [super setUpFieldEditorAttributes:editor];
    styleEditor(editor, [self textColor]);
    return editor;
}
@end

@interface WebAddress : NSTextField
@end
@implementation WebAddress
+ (Class)cellClass { return [WebAddressCell class]; }
- (void)updateInk {
    NSAppearance *theme = [self effectiveAppearance] ?: [NSApp effectiveAppearance];
    NSString *match = [theme bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
    NSColor *ink = [NSColor colorWithCalibratedWhite:[match isEqual:NSAppearanceNameDarkAqua] ? 0.96 : 0.10 alpha:1];
    [self setTextColor:ink];
    styleEditor([self currentEditor], ink);
}
- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateInk];
}
- (void)textDidChange:(NSNotification *)note {
    [super textDidChange:note];
    styleEditor([self currentEditor], [self textColor]);
}
@end

@interface WebBar : NSView
@property(nonatomic) BOOL editing;
@end
@implementation WebBar
- (void)drawRect:(NSRect)dirty {
    [[NSColor windowBackgroundColor] setFill];
    NSRectFill(dirty);
    CGFloat width = NSWidth([self bounds]);
    NSRect field = NSMakeRect(92, 9, width - 146, 34);
    if (_editing) rounded(NSInsetRect(field, -2, -2), 14, [NSColor keyboardFocusIndicatorColor]);
    rounded(field, 12, [NSColor textBackgroundColor]);
    [[NSColor gridColor] setFill];
    NSRectFill(NSMakeRect(0, 0, width, 1));
}
@end

enum { Back, Forward, Reload, Stop, Home };
@interface WebButton : NSButton
@end
@implementation WebButton
- (void)drawRect:(NSRect)dirty {
    if ([[self cell] isHighlighted])
        rounded(NSInsetRect([self bounds], 1, 1), 9, [NSColor selectedControlColor]);
    NSBezierPath *path = [NSBezierPath bezierPath];
    [path setLineWidth:2];
    [path setLineCapStyle:NSRoundLineCapStyle];
    [path setLineJoinStyle:NSRoundLineJoinStyle];
    [([self isEnabled] ? [NSColor controlTextColor] : [NSColor disabledControlTextColor]) setStroke];
    switch ([self tag]) {
        case Back: case Forward: {
            CGFloat dx = [self tag] == Back ? 3 : -3;
            [path moveToPoint:NSMakePoint(17+dx, 10)];
            [path lineToPoint:NSMakePoint(17-dx, 17)];
            [path lineToPoint:NSMakePoint(17+dx, 24)];
            break;
        }
        case Reload:
            [path appendBezierPathWithArcWithCenter:NSMakePoint(17, 17) radius:7 startAngle:30 endAngle:330];
            [path moveToPoint:NSMakePoint(18, 14)];
            [path lineToPoint:NSMakePoint(23, 14)];
            [path lineToPoint:NSMakePoint(23, 9)];
            break;
        case Stop:
            [path moveToPoint:NSMakePoint(11, 11)]; [path lineToPoint:NSMakePoint(23, 23)];
            [path moveToPoint:NSMakePoint(23, 11)]; [path lineToPoint:NSMakePoint(11, 23)];
            break;
        case Home:
            [path moveToPoint:NSMakePoint(9, 17)];  [path lineToPoint:NSMakePoint(17, 9)];
            [path lineToPoint:NSMakePoint(25, 17)]; [path moveToPoint:NSMakePoint(11, 15)];
            [path lineToPoint:NSMakePoint(11, 24)]; [path lineToPoint:NSMakePoint(23, 24)];
            [path lineToPoint:NSMakePoint(23, 15)];
            break;
    }
    [path stroke];
}
@end

static NSButton *tool(NSView *bar, CGFloat x, NSInteger tag, NSString *name, id owner, SEL action) {
    WebButton *button = [[[WebButton alloc] initWithFrame:NSMakeRect(x, 9, 34, 34)] autorelease];
    [button setBordered:NO];
    [button setTitle:name];
    [button setToolTip:name];
    [button setTag:tag];
    [button setTarget:owner];
    [button setAction:action];
    if (tag == Home || tag == Reload) [button setAutoresizingMask:NSViewMinXMargin];
    [bar addSubview:button];
    return button;
}

static void centered(NSString *text, NSPoint point, NSFont *font, NSColor *color) {
    NSDictionary *attrs = @{NSFontAttributeName:font, NSForegroundColorAttributeName:color};
    point.x -= [text sizeWithAttributes:attrs].width / 2;
    [text drawAtPoint:point withAttributes:attrs];
}

@interface WebStart : NSView
@property(nonatomic, copy) NSString *message;
@end
@implementation WebStart
- (void)drawRect:(NSRect)dirty {
    [[NSColor textBackgroundColor] setFill];
    NSRectFill(dirty);
    CGFloat x = NSMidX([self bounds]), y = NSMidY([self bounds]);
    rounded(NSMakeRect(x-36, y+14, 72, 72), 20,
            [NSColor colorWithCalibratedRed:0.11 green:0.39 blue:0.84 alpha:1]);
    [[NSColor whiteColor] setStroke];
    NSBezierPath *globe = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(x-22, y+28, 44, 44)];
    [globe appendBezierPathWithOvalInRect:NSMakeRect(x-10, y+28, 20, 44)];
    [globe moveToPoint:NSMakePoint(x-22, y+50)];
    [globe lineToPoint:NSMakePoint(x+22, y+50)];
    [globe setLineWidth:2.5];
    [globe stroke];
    NSString *heading = _message ?: appName;
    CGFloat available = MAX(1, NSWidth([self bounds]) - 42);
    NSFont *font = [NSFont boldSystemFontOfSize:28];
    CGFloat length = [heading sizeWithAttributes:@{NSFontAttributeName:font}].width;
    if (length > available) font = [NSFont boldSystemFontOfSize:floor(28 * available / length)];
    centered(heading, NSMakePoint(x, y-36), font, [NSColor textColor]);
    centered(_message ? @"Check the address and try again." : @"Search DuckDuckGo or enter a website above.",
             NSMakePoint(x, y-68), [NSFont systemFontOfSize:15], [NSColor secondaryLabelColor]);
}
- (void)dealloc {
    [_message release];
    [super dealloc];
}
@end

static NSMenu *submenu(NSMenu *main, NSString *name) {
    NSMenu *menu = [[[NSMenu alloc] initWithTitle:name] autorelease];
    [[main addItemWithTitle:name action:NULL keyEquivalent:@""] setSubmenu:menu];
    return menu;
}

// Intercept the Linux shortcut before the field editor treats Control-A
// as its Emacs binding. Command-A and the Edit menu share the same action.
@interface WebWindow : NSWindow
@end
@implementation WebWindow
- (BOOL)performKeyEquivalent:(NSEvent *)event {
    NSUInteger modifiers = [event modifierFlags] &
        (NSCommandKeyMask | NSControlKeyMask | NSAlternateKeyMask | NSShiftKeyMask);
    NSString *key = [[event charactersIgnoringModifiers] lowercaseString];
    if (modifiers == NSControlKeyMask || modifiers == NSCommandKeyMask ||
        modifiers == (NSControlKeyMask | NSShiftKeyMask)) {
        id controller = [self delegate];
        if ([key isEqual:@"v"] || [key isEqual:@"\026"]) [controller paste:self];
        else if ([key isEqual:@"c"] || [key isEqual:@"\003"]) [controller copy:self];
        else if ([key isEqual:@"x"] || [key isEqual:@"\030"]) [controller cut:self];
        else if ([key isEqual:@"a"] || [key isEqual:@"\001"]) [controller selectAll:self];
        else return [super performKeyEquivalent:event];
        return YES;
    }
    return [super performKeyEquivalent:event];
}
@end

static char webState;

@interface WebController : NSObject <NSApplicationDelegate, NSWindowDelegate, NSTextFieldDelegate, WKNavigationDelegate> {
    NSWindow *window;
    WebBar *bar;
    WKWebView *web;
    WebStart *start;
    WebAddress *address;
    NSButton *back, *forward, *reload;
    NSURL *requested;
    NSString *downloadNotice;
}
@end

@implementation WebController
- (void)menus {
    NSMenu *menu = [[[NSMenu alloc] initWithTitle:appName] autorelease];
    NSMenu *app = submenu(menu, appName);
    [app addItemWithTitle:@"Quit MacnCheez Web" action:@selector(terminate:) keyEquivalent:@"q"];
    NSMenu *edit = submenu(menu, @"Edit");
    [[edit addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"] setTarget:self];
    [[edit addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"] setTarget:self];
    [[edit addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"] setTarget:self];
    [[edit addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"] setTarget:self];
    NSMenu *go = submenu(menu, @"Go");
    [[go addItemWithTitle:@"Open Location…" action:@selector(focus:) keyEquivalent:@"l"] setTarget:self];
    [[go addItemWithTitle:@"Back" action:@selector(back:) keyEquivalent:@"["] setTarget:self];
    [[go addItemWithTitle:@"Forward" action:@selector(forward:) keyEquivalent:@"]"] setTarget:self];
    [[go addItemWithTitle:@"Reload or Stop" action:@selector(refresh:) keyEquivalent:@"r"] setTarget:self];
    [[go addItemWithTitle:@"Start Page" action:@selector(home:) keyEquivalent:@""] setTarget:self];
    [NSApp setMainMenu:menu];
}

- (void)paste:(id)sender {
    id editor = [address currentEditor];
    if (editor) [editor paste:sender];
    else if (![web isHidden]) MCWebEdit(web, @"paste");
    else {
        [address selectText:nil];
        [(id)[address currentEditor] paste:sender];
    }
}

- (void)copy:(id)sender {
    id editor = [address currentEditor];
    if (editor) [editor copy:sender];
    else if (![web isHidden]) MCWebEdit(web, @"copy");
}

- (void)cut:(id)sender {
    id editor = [address currentEditor];
    if (editor) [editor cut:sender];
    else if (![web isHidden]) MCWebEdit(web, @"cut");
}

- (void)selectAll:(id)sender {
    id editor = [address currentEditor];
    if (editor) [editor selectAll:sender];
    else if (![web isHidden]) MCWebEdit(web, @"selectAll");
    else [address selectText:nil];
}

- (void)focus:(id)sender {
    [window makeFirstResponder:address];
    [address selectText:nil];
}

- (void)controlTextDidBeginEditing:(NSNotification *)note {
    [bar setEditing:YES];
    [bar setNeedsDisplay:YES];
}
- (void)controlTextDidEndEditing:(NSNotification *)note {
    [bar setEditing:NO];
    [bar setNeedsDisplay:YES];
}

- (void)showStart:(NSString *)message {
    [web setHidden:YES];
    [start setMessage:message];
    [start setHidden:NO];
    [start setNeedsDisplay:YES];
    [window setTitle:downloadNotice ?: appName];
    [reload setEnabled:requested != nil];
    [reload setTag:Reload];
    [reload setNeedsDisplay:YES];
    [back setEnabled:[web canGoBack]];
    [forward setEnabled:[web canGoForward]];
    [self focus:nil];
}

- (void)home:(id)sender {
    [web stopLoading];
    [requested release];
    requested = nil;
    [window makeFirstResponder:nil];
    [address setStringValue:@""];
    [self showStart:nil];
    [back setEnabled:[web URL] != nil];
}

- (void)sync {
    if (![start isHidden]) return;
    NSURL *url = [web URL] ?: requested;
    if (url && ![address currentEditor]) [address setStringValue:[url absoluteString]];
    NSString *title = downloadNotice ?: [web title];
    if (![title length]) title = [url host];
    [window setTitle:[title length] ? [NSString stringWithFormat:@"%@ — %@", title, appName] : appName];
    [back setEnabled:[web canGoBack]];
    [forward setEnabled:[web canGoForward]];
    [reload setEnabled:YES];
    [reload setTag:[web isLoading] ? Stop : Reload];
    [reload setToolTip:[web isLoading] ? @"Stop" : @"Reload"];
    [reload setNeedsDisplay:YES];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (context == &webState) [self sync];
    else [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}

- (void)clearDownloadNotice {
    [downloadNotice release];
    downloadNotice = nil;
    if ([start isHidden]) [self sync];
    else [window setTitle:appName];
}

- (void)downloadChanged:(NSNotification *)note {
    NSDictionary *info = [note userInfo];
    NSString *status = info[@"status"];
    NSString *text = @"Download failed";
    BOOL pending = [status isEqual:@"started"];
    if (pending) text = @"Downloading…";
    else if ([status isEqual:@"saved"])
        text = [NSString stringWithFormat:@"Saved to Downloads — %@", info[@"name"]];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(clearDownloadNotice) object:nil];
    [downloadNotice release];
    downloadNotice = [text copy];
    [window setTitle:[NSString stringWithFormat:@"%@ — %@", text, appName]];
    if (!pending) [self performSelector:@selector(clearDownloadNotice) withObject:nil afterDelay:5];
}

- (void)createView {
    WKWebViewConfiguration *config = [[[WKWebViewConfiguration alloc] init] autorelease];
    web = [[[WKWebView alloc] initWithFrame:[start frame] configuration:config] autorelease];
    if (!web) return;
    [web setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [web setNavigationDelegate:self];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(downloadChanged:)
        name:@"MCWebDownload" object:web];
    [web setHidden:YES];
    [[window contentView] addSubview:web];
    for (NSString *key in @[@"title", @"canGoBack", @"canGoForward"])
        [web addObserver:self forKeyPath:key options:0 context:&webState];
}

- (void)reveal {
    [start setHidden:YES];
    [web setHidden:NO];
    [window makeFirstResponder:web];
}

- (void)openURL:(NSURL *)url {
    if (!webURL(url)) return;
    [url retain];
    [requested release];
    requested = url;
    [window makeFirstResponder:nil];
    [address setStringValue:[url absoluteString]];
    if (!web) {
        [self showStart:@"WebKit is unavailable"];
        return;
    }
    [self reveal];
    [web loadRequest:[NSURLRequest requestWithURL:url]];
}

- (void)submit:(id)sender {
    NSURL *url = destination([address stringValue]);
    if (url) [self openURL:url];
    else if ([[address stringValue] length]) [self showStart:@"Invalid web address"];
    else [self home:nil];
}

- (void)back:(id)sender {
    if (![start isHidden] && !requested && [web URL]) {
        [self reveal];
        [self sync];
    } else if ([web canGoBack]) {
        [self reveal];
        [web goBack];
    }
}

- (void)forward:(id)sender {
    if ([web canGoForward]) {
        [self reveal];
        [web goForward];
    }
}

- (void)refresh:(id)sender {
    if (![start isHidden]) {
        if (requested) [self openURL:requested];
    } else if ([web isLoading]) {
        [web stopLoading];
        [self sync];
    } else {
        [web reload];
    }
}

- (void)webView:(WKWebView *)view didStartProvisionalNavigation:(WKNavigation *)navigation { [self sync]; }
- (void)webView:(WKWebView *)view didCommitNavigation:(WKNavigation *)navigation { [self sync]; }
- (void)webView:(WKWebView *)view didFinishNavigation:(WKNavigation *)navigation { [self sync]; }
- (void)webView:(WKWebView *)view didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if ([start isHidden] && [error code] != NSURLErrorCancelled) {
        NSString *message = [[error domain] isEqual:WKErrorDomain] ? [error localizedDescription] : nil;
        [self showStart:message ?: @"Couldn’t open this page"];
    } else {
        [self sync];
    }
}
- (void)webView:(WKWebView *)view didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self webView:view didFailProvisionalNavigation:navigation withError:error];
}

- (void)application:(NSApplication *)app openURLs:(NSArray *)urls {
    for (NSURL *url in urls) {
        if (!webURL(url)) continue;
        [self openURL:url];
        [window makeKeyAndOrderFront:nil];
        [app activateIgnoringOtherApps:YES];
        break;
    }
}

- (void)windowWillClose:(NSNotification *)note {
    for (NSString *key in @[@"title", @"canGoBack", @"canGoForward"])
        [web removeObserver:self forKeyPath:key];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [downloadNotice release];
    downloadNotice = nil;
    [web setNavigationDelegate:nil];
    [web stopLoading];
    [NSApp terminate:nil];
}

- (void)show {
    [self menus];
    NSRect screen = [[NSScreen mainScreen] visibleFrame];
    CGFloat width = MIN(1080, NSWidth(screen) * 0.88);
    CGFloat height = MIN(740, NSHeight(screen) * 0.84);
    window = [[WebWindow alloc] initWithContentRect:NSMakeRect(0, 0, width, height)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                  NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
        backing:NSBackingStoreBuffered defer:NO];
    [window setDelegate:self];
    [window setAcceptsMouseMovedEvents:YES];
    [window setMinSize:NSMakeSize(460, 340)];
    NSView *body = [window contentView];
    bar = [[[WebBar alloc] initWithFrame:NSMakeRect(0, height-barHeight, width, barHeight)] autorelease];
    [bar setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
    [body addSubview:bar];
    back = tool(bar, 10, Back, @"Back", self, @selector(back:));
    forward = tool(bar, 48, Forward, @"Forward", self, @selector(forward:));
    reload = tool(bar, width-89, Reload, @"Reload", self, @selector(refresh:));
    tool(bar, width-44, Home, @"Start Page", self, @selector(home:));
    address = [[[WebAddress alloc] initWithFrame:NSMakeRect(103, 14, width-195, 23)] autorelease];
    [address setAutoresizingMask:NSViewWidthSizable];
    [address setBezeled:NO];
    [address setBordered:NO];
    [address setEditable:YES];
    [address setDelegate:self];
    [address setFocusRingType:NSFocusRingTypeNone];
    [address setDrawsBackground:NO];
    [[address cell] setPlaceholderString:@"Search or enter an address"];
    [address setFont:[NSFont systemFontOfSize:15]];
    [address setTarget:self];
    [address setAction:@selector(submit:)];
    [bar addSubview:address];
    [address updateInk];
    start = [[[WebStart alloc] initWithFrame:NSMakeRect(0, 0, width, height-barHeight)] autorelease];
    [start setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [body addSubview:start];
    [self createView];
    [window center];
    [window makeKeyAndOrderFront:nil];
    [self home:nil];
    [NSApp activateIgnoringOtherApps:YES];
}
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        MCWebRegister();
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        WebController *controller = [[WebController alloc] init];
        [NSApp setDelegate:controller];
        [controller show];
        for (int i = 1; i < argc; ++i) {
            NSURL *url = [NSURL URLWithString:[NSString stringWithUTF8String:argv[i]]];
            if (webURL(url)) {
                [controller openURL:url];
                break;
            }
        }
        [NSApp run];
        [controller release];
    }
    return 0;
}
