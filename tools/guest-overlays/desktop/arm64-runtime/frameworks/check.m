// SPDX-License-Identifier: GPL-3.0-or-later
#import "MetricKit.h"
#import <CoreLocation/CLLocation.h>
#include <stdio.h>
@interface MXDiagnosticPayload (Producer)
- (instancetype)initWithGuestDiagnostic:(MXDiagnostic *)d
                                   from:(NSDate *)begin
                                     to:(NSDate *)end;
@end
@interface MXMetricManager (Producer)
- (void)publishGuestDiagnostic:(MXDiagnosticPayload *)payload;
@end
@interface Receiver : NSObject <MXMetricManagerSubscriber>
@property(nonatomic) int deliveries;
@end
@implementation Receiver
- (void)didReceiveDiagnosticPayloads:(NSArray *)payloads {
  _deliveries += (int)payloads.count;
  [[MXMetricManager sharedManager] removeSubscriber:self];
}
@end
#import "History.h"
extern NSString *const AVCaptureSessionInterruptionEndedNotification;
extern NSString *const AVCaptureSessionWasInterruptedNotification;
extern NSString *const EKEventStoreChangedNotification;
@interface Visitor : NSObject <CNChangeHistoryEventVisitor>
@property(nonatomic) int flags;
@end
@implementation Visitor
- (void)visitDeleteContactEvent:(CNChangeHistoryDeleteContactEvent *)event {
  if ([event.contactIdentifier isEqualToString:@"sample"])
    _flags |= 1;
}
- (void)visitDropEverythingEvent:(CNChangeHistoryDropEverythingEvent *)event {
  _flags |= 2;
}
- (void)visitAddContactEvent:(CNChangeHistoryAddContactEvent *)event {
  if (event.contact && !event.containerIdentifier)
    _flags |= 4;
}
- (void)visitUpdateContactEvent:(CNChangeHistoryUpdateContactEvent *)event {
  if (event.contact)
    _flags |= 8;
}
@end
static int checkEvents(void) {
  if (!EKEventStoreChangedNotification.length ||
      !AVCaptureSessionWasInterruptedNotification.length ||
      !AVCaptureSessionInterruptionEndedNotification.length ||
      [AVCaptureSessionWasInterruptedNotification
          isEqual:AVCaptureSessionInterruptionEndedNotification])
    return 7;
  Visitor *v = [Visitor new];
  if ([[CNChangeHistoryDeleteContactEvent alloc]
          initWithDeletedIdentifier:@""] ||
      [[CNChangeHistoryUpdateContactEvent alloc] initWithUpdatedContact:nil])
    return 8;
  NSMutableString *s = [@"sample" mutableCopy];
  id deletion =
      [[CNChangeHistoryDeleteContactEvent alloc] initWithDeletedIdentifier:s];
  [s appendString:@" modified"];
  [[deletion copy] acceptEventVisitor:v];
  [[CNChangeHistoryDropEverythingEvent new] acceptEventVisitor:v];
  CNContact *c = [NSClassFromString(@"CNContact") new];
  [[[CNChangeHistoryAddContactEvent alloc] initWithAddedContact:c container:nil]
      acceptEventVisitor:v];
  [[[CNChangeHistoryUpdateContactEvent alloc] initWithUpdatedContact:c]
      acceptEventVisitor:v];
  if (v.flags != 15)
    return 9;
  puts("Contacts visitor, deletion snapshot and notification keys passed");
  return 0;
}
int main(void) {
  @autoreleasepool {
    int result = checkEvents();
    if (result)
      return result;
    CLLocation *a = [[CLLocation alloc] initWithLatitude:55 longitude:12];
    CLLocation *b = [[CLLocation alloc] initWithLatitude:56 longitude:12];
    double d = [a distanceFromLocation:b];
    if (!(d > 110000 && d < 112000) || kCLLocationAccuracyBest != -1 ||
        kCLLocationAccuracyHundredMeters != 100)
      return 1;
    printf("Location distance %.1f m\n", d);
    MXMetricManager *manager = [MXMetricManager sharedManager];
    if (!manager || manager != [MXMetricManager sharedManager] ||
        manager.pastDiagnosticPayloads.count)
      return 2;
    Receiver *receiver = [Receiver new];
    [manager addSubscriber:receiver];
    [manager addSubscriber:receiver];
    NSDate *now = [NSDate date];
    NSDate *begin = [now dateByAddingTimeInterval:-3];
    MXHangDiagnostic *hang = [MXHangDiagnostic new];
    [hang setValue:[[NSMeasurement alloc]
                       initWithDoubleValue:3
                                      unit:[NSUnitDuration seconds]]
            forKey:@"hangDuration"];
    if ([[MXDiagnosticPayload alloc] initWithGuestDiagnostic:hang
                                                        from:now
                                                          to:begin])
      return 3;
    MXDiagnosticPayload *payload =
        [[MXDiagnosticPayload alloc] initWithGuestDiagnostic:hang
                                                        from:begin
                                                          to:now];
    if (payload.hangDiagnostics.firstObject != hang || payload.crashDiagnostics)
      return 4;
    [manager publishGuestDiagnostic:payload];
    NSArray *snapshot = manager.pastDiagnosticPayloads;
    [manager publishGuestDiagnostic:payload];
    if (receiver.deliveries != 1 || snapshot.count != 1 ||
        manager.pastDiagnosticPayloads.count != 2)
      return 5;
    NSDictionary *json =
        [NSJSONSerialization JSONObjectWithData:[payload JSONRepresentation]
                                        options:0
                                          error:NULL];
    if ([json[@"hangDiagnostics"][0][@"hangDuration"][@"value"] intValue] != 3)
      return 6;
    puts("MetricKit diagnostic subscription and JSON passed");
  }
  return 0;
}
