// SPDX-License-Identifier: GPL-3.0-or-later
#import "ProxyConfiguration.h"
#include <stdio.h>
#include <string.h>

extern id nw_endpoint_create_host(const char *, const char *);
extern const char *nw_endpoint_get_hostname(id);
extern id nw_tls_create_options(void);

#define CHECK(test) do { if (!(test)) { printf("FAIL proxy configuration line %d\n", __LINE__); return 1; } } while (0)

int main(void) {
    @autoreleasepool {
        CHECK(!nw_proxy_config_create_socksv5(nil));
        CHECK(!nw_proxy_config_create_http_connect(nil, nil));
        id host = nw_endpoint_create_host("proxy.example.org", "3128");
        id address = nw_endpoint_create_host("127.0.0.1", "1080");
        id tls = nw_tls_create_options();
        CHECK(host && address && tls);
        DarlingProxyConfiguration *plain = nw_proxy_config_create_http_connect(host, nil);
        DarlingProxyConfiguration *secure = nw_proxy_config_create_http_connect(host, tls);
        DarlingProxyConfiguration *socks = nw_proxy_config_create_socksv5(address);
        CHECK(plain && secure && socks);
        [host release];
        [address release];
        [tls release];
        CHECK(plain.kind == DarlingHTTPConnect && !plain.tlsOptions);
        CHECK(secure.kind == DarlingHTTPConnect && secure.tlsOptions == tls);
        CHECK(socks.kind == DarlingSOCKSv5 && !socks.tlsOptions);
        CHECK(socks.endpoint == address && secure.endpoint == plain.endpoint);
        DarlingProxyConfiguration *copy = [secure copy];
        [plain release];
        [secure release];
        [socks release];
        CHECK(!strcmp(nw_endpoint_get_hostname(copy.endpoint), "proxy.example.org"));
        CHECK([copy.tlsOptions class]);
        [copy release];
    }
    puts("PASS proxy configurations");
    return 0;
}
