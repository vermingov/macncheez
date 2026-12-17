// SPDX-License-Identifier: GPL-3.0-or-later
#import "ProxyConfiguration.h"

extern const char *nw_endpoint_get_hostname(id endpoint);
extern const struct sockaddr *nw_endpoint_get_address(id endpoint);

@implementation DarlingProxyConfiguration
@synthesize kind = _kind, endpoint = _endpoint, tlsOptions = _tlsOptions;

- (instancetype)initWithKind:(DarlingProxyKind)kind endpoint:(id)endpoint tlsOptions:(id)tlsOptions {
    if ((self = [super init])) {
        if (!endpoint || (!nw_endpoint_get_hostname(endpoint) && !nw_endpoint_get_address(endpoint))) {
            [self release];
            return nil;
        }
        _kind = kind;
        _endpoint = [endpoint retain];
        _tlsOptions = [tlsOptions retain];
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}

- (void)dealloc {
    [_endpoint release];
    [_tlsOptions release];
    [super dealloc];
}
@end

// https://developer.apple.com/documentation/network/nw_proxy_config_create_http_connect(_:_:)
id nw_proxy_config_create_http_connect(id endpoint, id tlsOptions) {
    return [[DarlingProxyConfiguration alloc] initWithKind:DarlingHTTPConnect
                                                  endpoint:endpoint tlsOptions:tlsOptions];
}

// https://developer.apple.com/documentation/network/nw_proxy_config_create_socksv5(_:)
id nw_proxy_config_create_socksv5(id endpoint) {
    return [[DarlingProxyConfiguration alloc] initWithKind:DarlingSOCKSv5
                                                  endpoint:endpoint tlsOptions:nil];
}
