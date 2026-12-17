// SPDX-License-Identifier: GPL-3.0-or-later
#import "../../../FoundationABI.h"
@protocol NSCopying @end
@interface NSURL : NSObject <NSCopying> @end
@interface NSDate : NSObject @end
@interface NSNumber : NSObject
@property(readonly) signed char boolValue;
@end
typedef NSString *NSURLResourceKey __attribute__((swift_newtype(struct)));
typedef NSString *NSURLUbiquitousItemDownloadingStatus __attribute__((swift_newtype(struct)));
extern NSURLResourceKey const _Nonnull NSURLIsApplicationKey __attribute__((swift_name("NSURLResourceKey.isApplicationKey")));
extern NSURLResourceKey const _Nonnull NSURLUbiquitousItemUploadingErrorKey __attribute__((swift_name("NSURLResourceKey.ubiquitousItemUploadingErrorKey")));
extern NSURLResourceKey const _Nonnull NSURLUbiquitousItemDownloadingStatusKey __attribute__((swift_name("NSURLResourceKey.ubiquitousItemDownloadingStatusKey")));
@interface NSString (Keys)
- (signed char)isEqualToString:(NSString *_Nonnull)other;
- (unsigned long)hash;
@end
@interface NSLocale : NSObject @end
typedef unsigned long NSLocaleLanguageDirection;
@interface NSUnitConverter : NSObject @end
@interface NSDimension : NSObject
@property(readonly, nonnull) NSString *symbol;
@property(readonly, nonnull) NSUnitConverter *converter;
+ (nonnull instancetype)baseUnit;
- (nonnull instancetype)initWithSymbol:(nonnull NSString *)symbol converter:(nonnull NSUnitConverter *)converter;
@end
@interface NSUnitTemperature : NSDimension
@property(class, readonly, nonnull) NSUnitTemperature *fahrenheit;
@property(class, readonly, nonnull) NSUnitTemperature *celsius;
@end
@protocol NSCoding @end
@protocol NSSecureCoding <NSCoding> @end
@interface NSData : NSObject @end
@interface NSKeyedArchiver : NSObject
+ (nullable NSData *)archivedDataWithRootObject:(nonnull id)object requiringSecureCoding:(signed char)secure
                                        error:(NSError *_Nullable *_Nullable)error
        __attribute__((swift_name("encodeSecure(_:required:)")));
@end
@interface NSKeyedUnarchiver : NSObject @end
extern NSString *_Nonnull NSHomeDirectory(void);
typedef enum __attribute__((flag_enum)) NSURLBookmarkResolutionOptions : unsigned long {
    MCResolutionNoUI = 1 << 8
} NSURLBookmarkResolutionOptions;
@interface NSURL (Alias)
+ (nullable NSURL *)mcResolveAlias:(nonnull NSURL *)url options:(NSURLBookmarkResolutionOptions)options
                             error:(NSError *_Nullable *_Nullable)error;
@end
@interface NSTimeZone : NSObject <NSCopying> @end
