// SPDX-License-Identifier: GPL-3.0-or-later
#import "Geocoding.h"
#import <dispatch/dispatch.h>
#include <stdio.h>
#include <stdlib.h>

#define CHECK(x) do { if (!(x)) { fprintf(stderr, "Failed at %d\n", __LINE__); exit(1); } } while (0)
int main(void) {
    @autoreleasepool {
        CHECK(![[MKGeocodingRequest alloc] initWithAddressString:@"  "]);
        CHECK(![[MKReverseGeocodingRequest alloc] initWithLocation:nil]);
        MKGeocodingRequest *lookup = [[MKGeocodingRequest alloc] initWithAddressString:@"Copenhagen"];
        CHECK(lookup && lookup.region.span.latitudeDelta == 180 && !lookup.loading);
        [lookup getMapItemsWithCompletionHandler:^(NSArray<MKMapItem *> *items, NSError *error) {
            CHECK(!error && !lookup.loading && items.count == 1);
            MKMapItem *item = items.firstObject;
            CHECK([item.name isEqual:@"Copenhagen"] && [item.address.fullAddress isEqual:@"Copenhagen, DK"]);
            CHECK(item.location.coordinate.latitude > 55 && item.location.coordinate.latitude < 56);
            MKReverseGeocodingRequest *reverse = [[MKReverseGeocodingRequest alloc] initWithLocation:item.location];
            [reverse getMapItemsWithCompletionHandler:^(NSArray<MKMapItem *> *found, NSError *e) {
                CHECK(!e && [found.firstObject.address.fullAddress isEqual:item.address.fullAddress]);
                lookup.region = (MKCoordinateRegion){{0, 0}, {1, 1}};
                [lookup getMapItemsWithCompletionHandler:^(NSArray *none, NSError *missing) {
                    CHECK(!none && missing.code == 4);
                    [lookup getMapItemsWithCompletionHandler:^(NSArray *values, NSError *cancelled) {
                        CHECK(!values && cancelled.code == NSURLErrorCancelled && lookup.cancelled && !lookup.loading);
                        puts("PASS forward, reverse, region exclusion and cancellation");
                        exit(0);
                    }];
                    [lookup cancel];
                }];
            }];
        }];
        CHECK(lookup.loading);
        dispatch_main();
    }
}
