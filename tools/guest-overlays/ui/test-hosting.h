// SPDX-License-Identifier: GPL-3.0-or-later
#import "Hosting.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
@interface NSMutableData : NSObject
+ (instancetype)data;
@end
@interface NSKeyedArchiver : NSCoder
- (instancetype)initForWritingWithMutableData:(NSMutableData *)data;
- (void)encodeRect:(CGRect)rect forKey:(NSString *)key;
- (void)encodeInt:(int)value forKey:(NSString *)key;
- (void)finishEncoding;
@end
@interface NSKeyedUnarchiver : NSCoder
- (instancetype)initForReadingWithData:(NSMutableData *)data;
- (void)finishDecoding;
@end
static inline NSKeyedUnarchiver *_Nonnull hostingArchive(_Bool valid) {
    NSMutableData *data = [NSMutableData data];
    NSKeyedArchiver *writer = [[NSKeyedArchiver alloc] initForWritingWithMutableData:data];
    if (valid) [writer encodeRect:(CGRect){{7,9},{180,120}} forKey:@"NSFrame"];
    [writer encodeInt:0x12 forKey:@"NSvFlags"];
    [writer finishEncoding];
    return [[NSKeyedUnarchiver alloc] initForReadingWithData:data];
}
