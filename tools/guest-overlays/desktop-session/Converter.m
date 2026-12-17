// SPDX-License-Identifier: GPL-3.0-or-later
#import "Utility.h"
#import <stdlib.h>
#import <math.h>

@interface Converter : Utility {
    NSTextField *input, *output;
}
@end

@implementation Converter
- (void)populate:(NSView *)view {
    input = field(view, @"1", NSMakeRect(18,186,354,42), 24, YES);
    output = field(view, @"Choose a conversion", NSMakeRect(18,15,354,40), 21, NO);
    NSArray *keys = @[@"km → mi", @"mi → km", @"°C → °F", @"°F → °C", @"kg → lb", @"lb → kg"];
    for (int i=0; i<6; i++) {
        NSButton *item = button(view,self,[keys objectAtIndex:i],NSMakeRect(18+i%2*180,141-i/2*42,175,38));
        [item setTag:i];
    }
}
- (void)press:(NSButton *)sender {
    NSString *number = [[[input stringValue] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
                        stringByReplacingOccurrencesOfString:@"," withString:@"."];
    const char *s = [number UTF8String];
    char *end = NULL;
    double x = strtod(s, &end);
    if (s == end || *end != 0 || !isfinite(x)) {
        [output setStringValue:@"Enter a valid number"];
        return;
    }
    double values[] = { x/1.609344, x*1.609344, x*1.8+32, (x-32)/1.8, x/0.45359237, x*0.45359237 };
    NSString *units[] = { @"mi", @"km", @"°F", @"°C", @"lb", @"kg" };
    int index = (int)[sender tag];
    [output setStringValue:[NSString stringWithFormat:@"%.10g %@", values[index], units[index]]];
}
@end

int main(void) {
    @autoreleasepool { return runUtility([Converter new], @"Converter", 390, 246); }
}
