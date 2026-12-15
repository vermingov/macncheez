#include "FoundationABI.h"
// Swift's resilient URL value must be initialized directly into caller-provided
// storage. Only the Swift runtime knows its layout.
#define SWIFT __attribute__((swiftcall))
#define RESULT __attribute__((swift_indirect_result)) void *
#define SYMBOL(name) __asm__("_" name)
SWIFT void homeURL(RESULT storage)
    SYMBOL("$s10Foundation3URLV13homeDirectoryACvgZ");
SWIFT void supportURL(RESULT storage)
    SYMBOL("$s10Foundation3URLV27applicationSupportDirectoryACvgZ");
@interface NSString (Directory)
- (NSString *)stringByAppendingPathComponent:(NSString *)part;
- (signed char)isEqualToString:(NSString *)other;
@end
@interface NSURL : NSObject
+ (instancetype)fileURLWithPath:(NSString *)path
                    isDirectory:(signed char)isDirectory;
- (NSString *)path;
@end
extern NSString *NSHomeDirectory(void);

// On x86-64 String and Optional<String> travel in two machine words.
// Forward both without interpreting the Swift runtime's representation.
typedef struct { unsigned long first, second; } SwiftString;
#define CONTEXT __attribute__((swift_context))
SWIFT SwiftString encodedHost(CONTEXT const void *value)
    SYMBOL("$s10Foundation13URLComponentsV11encodedHostSSSgvg");
SWIFT void parseComponents(RESULT result, SwiftString string, _Bool encode)
    SYMBOL("$s10Foundation13URLComponentsV6string25encodingInvalidCharactersACSgSSh_SbtcfC");
