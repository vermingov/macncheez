// SPDX-License-Identifier: GPL-3.0-or-later
#import "../FoundationABI.h"
extern int puts(const char *);
extern NSString *const UNErrorDomain;
extern NSString *const ASAuthorizationErrorDomain;
extern NSString *const ASAuthorizationPublicKeyCredentialAttestationKindNone;
extern NSString *const ASAuthorizationPublicKeyCredentialUserVerificationPreferenceDiscouraged;
extern NSString *const ASAuthorizationPublicKeyCredentialUserVerificationPreferencePreferred;
extern NSString *const ASAuthorizationPublicKeyCredentialUserVerificationPreferenceRequired;
extern NSString *const MPNowPlayingInfoPropertyCurrentPlaybackDate;
@interface NSString (Compare)
- (signed char)isEqualToString:(NSString *)other;
@end
@interface NSError (Domain)
- (NSString *)domain;
@end
@interface NSDate : NSObject
+ (instancetype)date;
@end
@interface NSDictionary : NSObject
+ (instancetype)dictionaryWithObjects:(const id [])values forKeys:(const id [])keys count:(unsigned long)n;
- (id)objectForKey:(id)key;
@end
int main(void) {
    @autoreleasepool {
        NSError *a = [NSError errorWithDomain:UNErrorDomain code:1 userInfo:0];
        NSError *b = [NSError errorWithDomain:ASAuthorizationErrorDomain code:1 userInfo:0];
        if (![a.domain isEqualToString:@"UNErrorDomain"] ||
            ![b.domain isEqualToString:@"com.apple.AuthenticationServices.AuthorizationError"]) return 1;
        if (![ASAuthorizationPublicKeyCredentialAttestationKindNone isEqualToString:@"none"] ||
            ![ASAuthorizationPublicKeyCredentialUserVerificationPreferenceDiscouraged isEqualToString:@"discouraged"] ||
            ![ASAuthorizationPublicKeyCredentialUserVerificationPreferencePreferred isEqualToString:@"preferred"] ||
            ![ASAuthorizationPublicKeyCredentialUserVerificationPreferenceRequired isEqualToString:@"required"]) return 2;
        NSDate *now = [NSDate date];
        NSDictionary *metadata = @{MPNowPlayingInfoPropertyCurrentPlaybackDate: now};
        if (!now || [metadata objectForKey:MPNowPlayingInfoPropertyCurrentPlaybackDate] != now) return 3;
        puts("Guest notification and authorization domains, standard option names and playback date key passed");
    }
}
