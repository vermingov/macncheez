// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../../../FoundationABI.h"
typedef struct DSPSplitComplex { float * _Nonnull realp, * _Nonnull imagp; } DSPSplitComplex;
extern double cos(double);
extern double sin(double);
typedef struct CATransform3D {
    double m11, m12, m13, m14;
    double m21, m22, m23, m24;
    double m31, m32, m33, m34;
    double m41, m42, m43, m44;
} CATransform3D;
@interface NSValue : NSObject
+ (instancetype _Nonnull)valueWithBytes:(const void *_Nonnull)value objCType:(const char *_Nonnull)type;
@end
static inline NSValue *_Nonnull MCTransformValue(CATransform3D transform) {
    return [NSValue valueWithBytes:&transform objCType:@encode(CATransform3D)];
}
typedef enum NLTokenUnit : long { NLTokenUnitWord, NLTokenUnitSentence, NLTokenUnitParagraph, NLTokenUnitDocument } NLTokenUnit;
typedef enum __attribute__((flag_enum)) NLTaggerOptions : unsigned long { NLTaggerOmitWords = 1 } NLTaggerOptions;
typedef NSString *NLTagScheme __attribute__((swift_newtype(struct)));
typedef NSString *NLTag __attribute__((swift_newtype(struct)));
typedef struct { unsigned long location, length; } MCTextRange;
@interface NSString (MCText)
- (const char *_Nullable)UTF8String;
@end
@interface NLTagger : NSObject
- (NSString *_Nullable)string;
- (void)enumerateTagsInRange:(MCTextRange)range unit:(NLTokenUnit)unit scheme:(NLTagScheme _Nonnull)scheme
                     options:(NLTaggerOptions)options usingBlock:(void (^_Nonnull)(NLTag _Nullable, MCTextRange, signed char *_Nonnull))block;
@end
static inline const char *_Nullable MCText(NLTagger *_Nonnull tagger) { return [[tagger string] UTF8String]; }
