// SPDX-License-Identifier: GPL-3.0-or-later
// Included inside PTYSession. Keep the saved profile and ANSI table intact.
static char desktopAppearanceContext;

- (void)applyDesktopColors:(NSString *)profile
{
    if (!getenv("MACNCHEEZ_APPEARANCE") || !TEXTVIEW || EXIT) return;
    iTermDisplayProfileMgr *manager = [iTermDisplayProfileMgr singleInstance];
    NSString *standard = [manager defaultProfileName];
    if (!profile || ![[manager profiles] objectForKey:profile]) profile = standard;
    if (![standard isEqual:profile] || [[manager backgroundImageForProfile:profile] length]) return;

    // iTerm persists the original system colors as fixed RGB components.
    // Only adapt neutral black-on-white or white-on-black defaults.
    NSColor *paper = [manager color:TYPE_BACKGROUND_COLOR forProfile:profile];
    NSColor *ink = [manager color:TYPE_FOREGROUND_COLOR forProfile:profile];
    NSColor *light = [paper redComponent] > 0.5 ? paper : ink;
    NSColor *shade = light == paper ? ink : paper;
    if ([light redComponent] < 0.9 || [light greenComponent] < 0.9 || [light blueComponent] < 0.9 ||
        [shade redComponent] > 0.2 || [shade greenComponent] > 0.2 || [shade blueComponent] > 0.2) return;

    BOOL dark = [[[NSApp effectiveAppearance] name] isEqual:NSAppearanceNameDarkAqua];
    NSColor *bg = [NSColor colorWithCalibratedWhite:dark ? 0.105 : 1 alpha:1];
    NSColor *fg = [NSColor colorWithCalibratedWhite:dark ? 0.93 : 0 alpha:1];
    [self setBackgroundColor:bg];
    [self setForegroundColor:fg];
    [self setCursorColor:fg];
    [self setCursorTextColor:bg];
    [self setBoldColor:dark ? [NSColor colorWithCalibratedRed:1 green:0.47 blue:0.42 alpha:1]
                              : [manager color:TYPE_BOLD_COLOR forProfile:profile]];
    [self setSelectionColor:[NSColor selectedTextBackgroundColor]];
    [self setSelectedTextColor:[NSColor selectedTextColor]];
    [self setCOLORFGBG_VALUE:dark ? @"15;0" : @"0;15"];
    [TEXTVIEW setNeedsDisplay:YES];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object
                       change:(NSDictionary *)change context:(void *)context
{
    if (context == &desktopAppearanceContext) {
        [self applyDesktopColors:[[self addressBookEntry] objectForKey:KEY_DISPLAY_PROFILE]];
        return;
    }
    [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}
