// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

@implementation NSURL (GuestAliasResolution)
+ (NSURL *)mcResolveAlias:(NSURL *)url options:(NSURLBookmarkResolutionOptions)options error:(NSError **)error {
    if ([self respondsToSelector:@selector(URLByResolvingAliasFileAtURL:options:error:)])
        return [self URLByResolvingAliasFileAtURL:url options:options error:error];
    if (![url checkResourceIsReachableAndReturnError:error]) return nil;
    NSNumber *isAlias = nil;
    if ([url getResourceValue:&isAlias forKey:NSURLIsAliasFileKey error:NULL] && isAlias && !isAlias.boolValue)
        return url;
    if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:nil];
    return nil;
}
@end
