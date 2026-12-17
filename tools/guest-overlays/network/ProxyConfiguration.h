// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import <Foundation/Foundation.h>

// The proxy and its endpoint are retained objects like other Network objects.
// https://developer.apple.com/documentation/network/nw_proxy_config_t
typedef enum {
    DarlingHTTPConnect,
    DarlingSOCKSv5,
} DarlingProxyKind;

@interface DarlingProxyConfiguration : NSObject <NSCopying> {
    DarlingProxyKind _kind;
    id _endpoint;
    id _tlsOptions;
}
@property(nonatomic, readonly) DarlingProxyKind kind;
@property(nonatomic, readonly, retain) id endpoint;
@property(nonatomic, readonly, retain) id tlsOptions;
@end

extern id nw_proxy_config_create_http_connect(id endpoint, id tlsOptions)
    __attribute__((ns_returns_retained));
extern id nw_proxy_config_create_socksv5(id endpoint) __attribute__((ns_returns_retained));
