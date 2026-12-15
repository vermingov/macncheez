#include "Directory.h"
extern int puts(const char *);
SWIFT NSURL *asNSURL(__attribute__((swift_context)) const void *value)
    SYMBOL("$s10Foundation3URLV19_bridgeToObjectiveCSo5NSURLCyF");
SWIFT SwiftString toSwift(NSString *string)
    SYMBOL("$sSS10FoundationE36_unconditionallyBridgeFromObjectiveCySSSo8NSStringCSgFZ");
SWIFT NSString *fromSwift(SwiftString string)
    SYMBOL("$sSS10FoundationE19_bridgeToObjectiveCSo8NSStringCyF");
SWIFT SwiftString urlString(CONTEXT const void *value)
    SYMBOL("$s10Foundation13URLComponentsV6stringSSSgvg");

static int checkURL(NSString *input, _Bool encode, NSString *host, NSString *url) {
  // Test storage is specific to the pinned x86-64 Foundation build. None of
  // the framework entry points make assumptions about URLComponents size.
  _Alignas(16) unsigned char storage[256] = {};
  parseComponents(storage, toSwift(input), encode);
  if (!url)
    return !*(void **)storage;
  if (!*(void **)storage)
    return 0;
  SwiftString actual = encodedHost(storage);
  if (!(actual.first || actual.second) || ![fromSwift(actual) isEqualToString:host])
    return 0;
  return [fromSwift(urlString(storage)) isEqualToString:url];
}

extern int checkComparator(void);
extern int checkFilePaths(void);
extern int checkPredicates(void);
int main(void) {
  @autoreleasepool {
    _Alignas(16) unsigned char storage[2][256] = {};
    homeURL(storage[0]);
    supportURL(storage[1]);
    if (![[asNSURL(storage[0]) path] isEqualToString:NSHomeDirectory()])
      return 1;
    NSString *dir = [NSHomeDirectory()
        stringByAppendingPathComponent:@"Library/Application Support"];
    if (![[asNSURL(storage[1]) path] isEqualToString:dir])
      return 2;
    NSString *escaped = @"https://a%20b.test:43/path";
    if (!checkURL(escaped, 0, @"a%20b.test", escaped) ||
        !checkURL(escaped, 1, @"a%20b.test", escaped))
      return 3;
    if (!checkURL(@"https://example.test/a b", 0, 0, 0) ||
        !checkURL(@"https://example.test/a b", 1, @"example.test", @"https://example.test/a%20b"))
      return 4;
    if (!checkURL(@"https://münich.test/b", 1, @"xn--mnich-kva.test", @"https://xn--mnich-kva.test/b"))
      return 5;
    if (!checkURL(@"https://example.test/a%zy", 1, @"example.test", @"https://example.test/a%25zy"))
      return 6;
    if (checkComparator()) return 7;
    if (checkPredicates()) return 8;
    if (checkFilePaths()) return 9;
    puts("Swift file paths, directories, strict URLs, percent escapes, IDNA, ordering and predicates passed");
  }
  return 0;
}
