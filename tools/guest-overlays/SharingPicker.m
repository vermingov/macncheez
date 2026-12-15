// SPDX-License-Identifier: GPL-3.0-or-later
#import "SharingPicker.h"
#import "PermissionABI.h"
extern NSString *const SCStreamErrorDomain;
extern Class NSClassFromString(NSString *);
extern struct dispatch_queue_s _dispatch_main_q;
@interface NSHashTable : NSObject
+ (instancetype)weakObjectsHashTable;
- (void)addObject:(id)object;
- (void)removeObject:(id)object;
- (NSArray *)allObjects;
@end
@interface NSMapTable : NSObject
+ (instancetype)weakToStrongObjectsMapTable;
- (void)setObject:(id)object forKey:(id)key;
- (void)removeObjectForKey:(id)key;
- (id)objectForKey:(id)key;
@end
@interface SCDisplay : NSObject
- (unsigned)displayID;
- (long)width;
- (long)height;
@end
@interface SCShareableContent : NSObject
+ (void)getCurrentProcessShareableContentWithCompletionHandler:(void (^)(SCShareableContent *,NSError *))callback;
- (NSArray *)displays;
@end
@interface SCContentFilter : NSObject
- (instancetype)initWithDisplay:(SCDisplay *)display excludingWindows:(NSArray *)excluded;
@end

enum { DisplayMode = 1 << 4, DisplayStyle = 2, Failed = -3802, Invalid = -3812, NoDisplay = -3814 };
@implementation SCContentSharingPickerConfiguration
- (instancetype)init {
    if ((self = [super init])) {
        _allowedPickerModes = 31;
        _allowsChangingSelectedContent = 1;
        _excludedWindowIDs = @[];
        _excludedBundleIDs = @[];
    }
    return self;
}
- (id)copyWithZone:(void *)zone {
    SCContentSharingPickerConfiguration *other = [SCContentSharingPickerConfiguration new];
    other.allowedPickerModes = self.allowedPickerModes;
    other.excludedWindowIDs = self.excludedWindowIDs;
    other.excludedBundleIDs = self.excludedBundleIDs;
    other.allowsChangingSelectedContent = self.allowsChangingSelectedContent;
    return other;
}
@end

@implementation SCContentSharingPicker {
    NSHashTable *_observers;
    NSMapTable *_configs;
    BOOL _presenting;
    unsigned long _generation;
}
@synthesize active = _active, defaultConfiguration = _defaultConfiguration, maximumStreamCount = _maximumStreamCount;
- (void)setDefaultConfiguration:(SCContentSharingPickerConfiguration *)configuration {
    @synchronized(self) {
        _defaultConfiguration = [configuration copy];
        ++_generation;
    }
}
- (SCContentSharingPickerConfiguration *)defaultConfiguration {
    @synchronized(self) { return [_defaultConfiguration copy]; }
}
- (void)setMaximumStreamCount:(NSNumber *)count {
    @synchronized(self) {
        _maximumStreamCount = [(id)count copy];
        ++_generation;
    }
}
- (NSNumber *)maximumStreamCount {
    @synchronized(self) { return _maximumStreamCount; }
}
+ (instancetype)sharedPicker {
    static SCContentSharingPicker *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [SCContentSharingPicker new]; });
    return shared;
}
- (instancetype)init {
    if ((self = [super init])) {
        _observers = [NSHashTable weakObjectsHashTable];
        _configs = [NSMapTable weakToStrongObjectsMapTable];
        _defaultConfiguration = [SCContentSharingPickerConfiguration new];
    }
    return self;
}
- (BOOL)isActive { @synchronized(self) { return _active; } }
- (void)setActive:(BOOL)active {
    @synchronized(self) {
        if (_active != active) ++_generation;
        _active = active;
    }
}
- (void)addObserver:(id)observer {
    if (observer) @synchronized(self) { [_observers addObject:observer]; }
}
- (void)removeObserver:(id)observer {
    if (observer) @synchronized(self) { [_observers removeObject:observer]; }
}
- (NSArray *)listeners {
    @synchronized(self) { return _observers.allObjects; }
}
- (void)setConfiguration:(SCContentSharingPickerConfiguration *)config forStream:(SCStream *)stream {
    if (!stream) return;
    @synchronized(self) {
        if (config) [_configs setObject:[config copy] forKey:stream];
        else [_configs removeObjectForKey:stream];
        ++_generation;
    }
}
- (void)failure:(long)code {
    NSError *error = [NSError errorWithDomain:SCStreamErrorDomain code:code userInfo:0];
    NSArray *listeners = self.listeners;
    for (unsigned long i=0; i<listeners.count; ++i)
        [listeners[i] contentSharingPickerStartDidFailWithError:error];
}
- (void)present { [self presentPickerForStream:0 usingContentStyle:0]; }
- (void)presentPickerUsingContentStyle:(long)style { [self presentPickerForStream:0 usingContentStyle:style]; }
- (void)presentPickerForStream:(SCStream *)stream { [self presentPickerForStream:stream usingContentStyle:0]; }
- (void)presentPickerForStream:(SCStream *)stream usingContentStyle:(long)style {
    SCContentSharingPickerConfiguration *config;
    unsigned long generation;
    @synchronized(self) {
        config = [(stream ? [_configs objectForKey:stream] : 0) ?: _defaultConfiguration copy];
        generation = _generation;
    }
    dispatch_async(&_dispatch_main_q, ^{
        // Never widen a window, application or exclusion request to the whole display.
        if (![self current:generation] || self->_presenting || self.maximumStreamCount ||
            (style && style != DisplayStyle) || !(config.allowedPickerModes & DisplayMode) ||
            config.excludedWindowIDs.count || config.excludedBundleIDs.count ||
            (stream && !config.allowsChangingSelectedContent)) {
            [self failure:Invalid];
            return;
        }
        Class<DarlingDisplaySelection> panel = NSClassFromString(@"DarlingDisplayPickerPanel");
        if (!panel) { [self failure:Failed]; return; }
        self->_presenting = 1;
        [SCShareableContent getCurrentProcessShareableContentWithCompletionHandler:
            ^(SCShareableContent *content, NSError *error) {
                dispatch_async(&_dispatch_main_q, ^{
                    [self chooseFrom:content.displays panel:panel stream:stream generation:generation error:error];
                });
            }];
    });
}
- (BOOL)current:(unsigned long)generation {
    @synchronized(self) { return _active && _generation == generation; }
}
- (void)chooseFrom:(NSArray *)displays panel:(Class<DarlingDisplaySelection>)panel
            stream:(SCStream *)stream generation:(unsigned long)generation error:(NSError *)error {
    SCContentFilter *filter = 0;
    long failure = error ? Failed : (!displays.count ? NoDisplay : 0);
    for (unsigned long i=0; !failure && [self current:generation]; ++i) {
        SCDisplay *display = displays[i % displays.count];
        if (!display.displayID || display.width <= 0 || display.height <= 0) {
            failure = NoDisplay;
            break;
        }
        long choice = [panel chooseDisplay:display.displayID width:display.width
                                    height:display.height hasNext:displays.count > 1];
        if (choice == 2 && displays.count > 1) continue;
        if (choice < 0) failure = Failed;
        if (choice == 1 && [self current:generation]) {
            filter = [[SCContentFilter alloc] initWithDisplay:display excludingWindows:@[]];
            if (!filter) failure = Failed;
        }
        break;
    }
    _presenting = 0;
    if (failure) { [self failure:failure]; return; }
    NSArray *listeners = self.listeners;
    for (unsigned long i=0; i<listeners.count; ++i) {
        if (filter && [self current:generation])
            [listeners[i] contentSharingPicker:self didUpdateWithFilter:filter forStream:stream];
        else [listeners[i] contentSharingPicker:self didCancelForStream:stream];
    }
}
@end
