// SPDX-License-Identifier: GPL-3.0-or-later
#import "Geocoding.h"
#import <objc/runtime.h>
#import <dispatch/dispatch.h>
#include <math.h>

@implementation MKAddress
- (instancetype)initWithFullAddress:(NSString *)full shortAddress:(NSString *)shortAddress {
    if (!full.length) return nil;
    if ((self = [super init])) {
        _fullAddress = [full copy];
        _shortAddress = [shortAddress copy];
    }
    return self;
}
@end

// Extend the original framework class without registering a duplicate class.
@implementation MKMapItem (GuestLocations)
- (instancetype)initWithLocation:(CLLocation *)location address:(MKAddress *)address {
    if (!location || !CLLocationCoordinate2DIsValid(location.coordinate)) return nil;
    if ((self = [self init])) {
        objc_setAssociatedObject(self, @selector(location), location, OBJC_ASSOCIATION_RETAIN);
        objc_setAssociatedObject(self, @selector(address), address, OBJC_ASSOCIATION_RETAIN);
    }
    return self;
}
- (CLLocation *)location { return objc_getAssociatedObject(self, _cmd); }
- (MKAddress *)address { return objc_getAssociatedObject(self, _cmd); }
- (NSString *)name { return objc_getAssociatedObject(self, _cmd); }
- (void)setName:(NSString *)name {
    objc_setAssociatedObject(self, @selector(name), name, OBJC_ASSOCIATION_COPY);
}
@end

static NSArray *places(void) {
    static NSArray *items;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *path = @"/System/Library/Frameworks/MapKit.framework/Versions/A/Places.plist";
        items = [NSArray arrayWithContentsOfFile:path];
    });
    return items;
}

static CLLocation *locationFor(NSDictionary *entry) {
    return [[CLLocation alloc] initWithLatitude:[entry[@"latitude"] doubleValue]
                                     longitude:[entry[@"longitude"] doubleValue]];
}

static MKMapItem *itemFor(NSDictionary *entry) {
    MKAddress *address = [[MKAddress alloc] initWithFullAddress:entry[@"address"]
                                                  shortAddress:entry[@"name"]];
    MKMapItem *item = [[MKMapItem alloc] initWithLocation:locationFor(entry) address:address];
    item.name = entry[@"name"];
    return item;
}

@interface MCMapLookup ()
@property(atomic, readwrite, getter=isLoading) BOOL loading;
@property(atomic, readwrite, getter=isCancelled) BOOL cancelled;
- (NSArray *)matches:(NSArray *)index;
@end

@implementation MCMapLookup
- (NSArray *)matches:(NSArray *)index { [self doesNotRecognizeSelector:_cmd]; return nil; }
- (void)cancel {
    @synchronized(self) {
        if (_loading) _cancelled = YES;
    }
}
- (void)getMapItemsWithCompletionHandler:(MCMapCompletion)handler {
    if (!handler) return;
    @synchronized(self) {
        if (_loading) {
            dispatch_async(dispatch_get_main_queue(), ^{
                handler(nil, [NSError errorWithDomain:@"MKErrorDomain" code:3 userInfo:nil]);
            });
            return;
        }
        _loading = YES;
        _cancelled = NO;
    }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        @autoreleasepool {
            NSArray *index = places();
            NSArray *matches = (index && !self.cancelled) ? [self matches:index] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                BOOL cancelled;
                @synchronized(self) {
                    self.loading = NO;
                    cancelled = self.cancelled;
                }
                if (cancelled)
                    handler(nil, [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCancelled userInfo:nil]);
                else if (!matches.count)
                    handler(nil, [NSError errorWithDomain:@"MKErrorDomain" code:index ? 4 : 2 userInfo:nil]);
                else
                    handler(matches, nil);
            });
        }
    });
}
@end

@implementation MKGeocodingRequest
- (instancetype)initWithAddressString:(NSString *)addressString {
    if (![addressString stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length)
        return nil;
    if ((self = [super init])) {
        _addressString = [addressString copy];
        _region = (MKCoordinateRegion){{0, 0}, {180, 360}};
    }
    return self;
}
- (NSArray *)matches:(NSArray *)index {
    MKCoordinateRegion bounds = self.region;
    NSString *query = [_addressString stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSMutableArray *results = [NSMutableArray array];
    for (NSDictionary *entry in index) {
        if ([entry[@"name"] caseInsensitiveCompare:query] != NSOrderedSame &&
            [entry[@"address"] caseInsensitiveCompare:query] != NSOrderedSame) continue;
        double lat = [entry[@"latitude"] doubleValue], lon = [entry[@"longitude"] doubleValue];
        if (fabs(lat - bounds.center.latitude) <= bounds.span.latitudeDelta / 2 &&
            fabs(remainder(lon - bounds.center.longitude, 360)) <= bounds.span.longitudeDelta / 2)
            [results addObject:itemFor(entry)];
    }
    return [results copy];
}
@end

@implementation MKReverseGeocodingRequest
- (instancetype)initWithLocation:(CLLocation *)location {
    if (!location || !CLLocationCoordinate2DIsValid(location.coordinate)) return nil;
    if ((self = [super init])) _location = location;
    return self;
}
- (NSArray *)matches:(NSArray *)index {
    // The local index only resolves nearby city centers. Never assign a
    // remote landmark or invent a house number when coverage is missing.
    double best = 5000;
    NSDictionary *closest = nil;
    for (NSDictionary *entry in index) {
        double distance = [_location distanceFromLocation:locationFor(entry)];
        if (distance < best) {
            closest = entry;
            best = distance;
        }
    }
    return closest ? @[itemFor(closest)] : @[];
}
@end
