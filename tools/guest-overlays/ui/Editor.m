// SPDX-License-Identifier: GPL-3.0-or-later
#import "Panels.h"
extern void *malloc(unsigned long);
extern void free(void *);
struct TextRange { unsigned long location, length; };
@interface NSString (Editor)
+ (instancetype)stringWithCharacters:(const unsigned short *)characters length:(unsigned long)length;
- (unsigned long)length;
- (signed char)isEqualToString:(NSString *)other;
- (void)getCharacters:(unsigned short *)buffer range:(struct TextRange)range;
@end
static void deliver(NSString *string, TextChange publish) {
    unsigned long count = [string length];
    unsigned short *buffer = malloc((count + 1) * sizeof(*buffer));
    if (!buffer) return;
    [string getCharacters:buffer range:(struct TextRange){0,count}];
    publish(buffer, count);
    free(buffer);
}

@implementation DarlingEditor {
    NSTextView *_text;
    TextChange _changed;
    _Bool _synchronizing;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        [self setHasVerticalScroller:1];
        _text = [[NSTextView alloc] initWithFrame:(CGRect){{0,0},[self contentSize]}];
        [_text setRichText:0];
        [_text setEditable:1];
        [_text setVerticallyResizable:1];
        [_text setHorizontallyResizable:0];
        [_text setDelegate:self];
        [self setDocumentView:_text];
    }
    return self;
}
- (void)dealloc { [_text setDelegate:0]; }
- (void)setFrameSize:(CGSize)size {
    [super setFrameSize:size];
    CGSize area = [self contentSize];
    if (_text.frame.size.height > area.height) area.height = _text.frame.size.height;
    [_text setFrameSize:area];
}
- (void)bindString:(NSString *)string change:(TextChange)change {
    _changed = change;
    if ([[_text string] isEqualToString:string]) return;
    _synchronizing = 1;
    [_text setString:string];
    _synchronizing = 0;
}
- (void)textDidChange:(id)note {
    if (_synchronizing || !_changed) return;
    NSString *string = [_text string];
    deliver(string, _changed);
}
@end

void setEditor(DarlingEditor *editor, const unsigned short *units, long count, TextChange change) {
    NSString *value = count ? [NSString stringWithCharacters:units length:count] : @"";
    [editor bindString:value change:change];
}

@implementation DarlingLineField
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self setDelegate:self];
    return self;
}
- (void)dealloc { [self setDelegate:0]; }
- (void)controlTextDidChange:(id)note {
    if (_publish && [self isEnabled]) deliver([self stringValue], _publish);
}
@end

void setLineField(DarlingLineField *field, const unsigned short *units, long count, TextChange change) {
    NSString *value = count ? [NSString stringWithCharacters:units length:count] : @"";
    field.publish = 0;
    if (![[field stringValue] isEqualToString:value]) [field setStringValue:value];
    field.publish = change;
}
