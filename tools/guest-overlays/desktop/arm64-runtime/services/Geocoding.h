// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import <Foundation/Foundation.h>
#import <CoreLocation/CLLocation.h>

typedef struct { double latitudeDelta, longitudeDelta; } MKCoordinateSpan;
typedef struct { CLLocationCoordinate2D center; MKCoordinateSpan span; } MKCoordinateRegion;

@interface MKAddress : NSObject
@property(nonatomic, readonly, copy) NSString *fullAddress;
@property(nonatomic, readonly, copy) NSString *shortAddress;
- (instancetype)initWithFullAddress:(NSString *)full shortAddress:(NSString *)shortAddress;
@end

@interface MKMapItem : NSObject
@end

@interface MKMapItem (GuestLocations)
- (instancetype)initWithLocation:(CLLocation *)location address:(MKAddress *)address;
@property(nonatomic, readonly) CLLocation *location;
@property(nonatomic, readonly) MKAddress *address;
@property(nonatomic, copy) NSString *name;
@end

typedef void (^MCMapCompletion)(NSArray<MKMapItem *> *, NSError *);
@interface MCMapLookup : NSObject
@property(atomic, readonly, getter=isLoading) BOOL loading;
@property(atomic, readonly, getter=isCancelled) BOOL cancelled;
@property(atomic, copy) NSLocale *preferredLocale;
- (void)getMapItemsWithCompletionHandler:(MCMapCompletion)handler;
- (void)cancel;
@end

@interface MKGeocodingRequest : MCMapLookup
@property(nonatomic, readonly, copy) NSString *addressString;
@property(atomic) MKCoordinateRegion region;
- (instancetype)initWithAddressString:(NSString *)addressString;
@end

@interface MKReverseGeocodingRequest : MCMapLookup
@property(nonatomic, readonly) CLLocation *location;
- (instancetype)initWithLocation:(CLLocation *)location;
@end
