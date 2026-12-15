#include "Directory.h"
SWIFT void bridgeURL(RESULT storage, NSURL *url)
    SYMBOL("$s10Foundation3URLV36_"
           "unconditionallyBridgeFromObjectiveCyACSo5NSURLCSgFZ");
SWIFT void homeURL(RESULT storage) {
  bridgeURL(storage, [NSURL fileURLWithPath:NSHomeDirectory() isDirectory:1]);
}
SWIFT void supportURL(RESULT storage) {
  NSString *dir = [NSHomeDirectory()
      stringByAppendingPathComponent:@"Library/Application Support"];
  bridgeURL(storage, [NSURL fileURLWithPath:dir isDirectory:1]);
}

SWIFT SwiftString percentEncodedHost(CONTEXT const void *value)
    SYMBOL("$s10Foundation13URLComponentsV18percentEncodedHostSSSgvg");
SWIFT SwiftString encodedHost(CONTEXT const void *value) {
  return percentEncodedHost(value);
}

SWIFT void legacyComponents(RESULT result, SwiftString string)
    SYMBOL("$s10Foundation13URLComponentsV6stringACSgSSh_tcfC");
SWIFT void encodeComponents(void *result, SwiftString string);

// The existing initializer owns the resilient Optional<URLComponents> layout.
__attribute__((visibility("hidden"))) SWIFT void finishComponents(void *result, SwiftString string) {
  legacyComponents(result, string);
}
SWIFT void parseComponents(RESULT result, SwiftString string, _Bool encode) {
  if (encode)
    encodeComponents(result, string);
  else
    legacyComponents(result, string);
}
