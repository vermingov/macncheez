// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "modules/Task.h"
#include <stddef.h>
#include <stdbool.h>
#include <stdint.h>
typedef signed char BOOL;
#define NO ((BOOL)0)
#define YES ((BOOL)1)
#define nil ((id)0)
typedef long NSInteger, NSTaskTerminationReason, NSQualityOfService;
enum { NSTaskTerminationReasonExit=1, NSTaskTerminationReasonUncaughtSignal=2,
       NSFileNoSuchFileError=4, NSExecutableLoadError=3587 };
@interface NSObject (Task)
+ (Class)class;
- (BOOL)isKindOfClass:(Class)other;
- (void)release;
- (id)copy;
- (id)mutableCopy;
- (unsigned long)countByEnumeratingWithState:(void *)state objects:(id *)objects count:(unsigned long)count;
@end
@interface NSString (Task)
- (const char *)fileSystemRepresentation;
- (NSString *)stringByStandardizingPath;
+ (NSString *)stringWithFormat:(NSString *)format, ...;
@end
@interface NSException : NSObject
+ (void)raise:(NSString *)name format:(NSString *)format, ...;
@end
@interface NSArray<__covariant T> : NSObject
- (unsigned long)count;
@end
@interface NSMutableArray : NSArray
- (void)removeAllObjects;
@end
@interface NSDictionary<__covariant Key, __covariant Object> : NSObject
- (id)objectForKey:(id)key;
- (unsigned long)count;
+ (instancetype)dictionaryWithObjects:(id *)objects forKeys:(id *)keys count:(unsigned long)count;
@end
@interface NSMutableDictionary : NSDictionary
@end
@interface NSNumber : NSObject
- (BOOL)boolValue;
@end
@interface NSFileHandle : NSObject
- (int)fileDescriptor;
- (void)closeFile;
@end
@interface NSPipe : NSObject
- (NSFileHandle *)fileHandleForReading;
- (NSFileHandle *)fileHandleForWriting;
@end
@interface NSFileManager : NSObject
+ (instancetype)defaultManager;
- (BOOL)isExecutableFileAtPath:(NSString *)path;
- (BOOL)fileExistsAtPath:(NSString *)path;
@end
@interface NSNotificationCenter : NSObject
+ (instancetype)defaultCenter;
- (void)postNotificationName:(NSString *)name object:(id)object;
@end
extern NSString *const NSInvalidArgumentException, *const NSInternalInconsistencyException;
extern NSString *const NSFilePathErrorKey, *const NSCocoaErrorDomain, *const NSPOSIXErrorDomain;
extern NSString *const NSTaskDidTerminateNotification;
extern void objc_setAssociatedObject(id, const void *, id, unsigned long);
extern id objc_getAssociatedObject(id, const void *);
extern void *malloc(size_t);
extern void free(void *);
extern const char ***_NSGetEnviron(void);
extern int getpid(void);
typedef int pid_t;
typedef unsigned sigset_t;
typedef void *posix_spawnattr_t, *posix_spawn_file_actions_t;
enum { POSIX_SPAWN_CLOEXEC_DEFAULT=0x4000, POSIX_SPAWN_SETSIGMASK=8,
       POSIX_SPAWN_SETSIGDEF=4, POSIX_SPAWN_SETPGROUP=2, POSIX_SPAWN_START_SUSPENDED=0x80 };
extern int posix_spawnattr_init(void **), posix_spawnattr_destroy(void **);
extern int posix_spawnattr_setsigmask(void **,const unsigned *), posix_spawnattr_setsigdefault(void **,const unsigned *);
extern int posix_spawnattr_setpgroup(void **,int);
extern int posix_spawnattr_setflags(void **,short), posix_spawnattr_getflags(void **,short *);
extern int posix_spawn_file_actions_init(void **), posix_spawn_file_actions_destroy(void **);
extern int posix_spawn_file_actions_addclose(void **,int), posix_spawn_file_actions_adddup2(void **,int,int);
extern int posix_spawn_file_actions_addinherit_np(void **,int), posix_spawn_file_actions_addchdir_np(void **,const char *);
extern int posix_spawn(int *,const char *,void **,void **,const char **,const char **);
extern int kill(int,int), waitpid(int,int *,int);
#define sigemptyset(m) (*(m) = 0)
#define sigfillset(m) (*(m) = ~0u)
#define WTERMSIG(s) ((s) & 127)
#define WIFSIGNALED(s) (WTERMSIG(s) != 0 && WTERMSIG(s) != 127)
#define WEXITSTATUS(s) (((s) >> 8) & 255)
typedef struct dispatch_source_s *dispatch_source_t;
typedef struct dispatch_queue_s *dispatch_queue_t;
typedef long dispatch_once_t;
extern const char _dispatch_source_type_proc;
#define DISPATCH_SOURCE_TYPE_PROC (&_dispatch_source_type_proc)
#define DISPATCH_PROC_EXIT 0x80000000u
#define DISPATCH_QUEUE_SERIAL NULL
#define QOS_CLASS_DEFAULT 0x15
extern void dispatch_once(dispatch_once_t *, void(^)(void));
extern dispatch_queue_t dispatch_queue_create(const char *,const void *);
extern dispatch_queue_t dispatch_get_global_queue(long,unsigned long);
extern dispatch_source_t dispatch_source_create(const void *,unsigned long,unsigned long,dispatch_queue_t);
extern void dispatch_source_set_event_handler(dispatch_source_t, void(^)(void));
extern void dispatch_resume(dispatch_source_t), dispatch_source_cancel(dispatch_source_t);
extern void dispatch_async(dispatch_queue_t,void(^)(void));
typedef void *CFRunLoopSourceRef, *CFRunLoopRef;
typedef struct {
    long version;
    void *info;
    void *retain, *release, *copyDescription, *equal, *hash, *schedule, *cancel;
    void (*perform)(void *);
} CFRunLoopSourceContext;
#define kCFAllocatorDefault NULL
extern const void *const kCFRunLoopDefaultMode;
extern CFRunLoopSourceRef CFRunLoopSourceCreate(const void *, long, CFRunLoopSourceContext *);
extern void CFRunLoopSourceInvalidate(CFRunLoopSourceRef);
extern void CFRunLoopRemoveSource(CFRunLoopRef,CFRunLoopSourceRef,const void *);
extern void CFRunLoopWakeUp(CFRunLoopRef), CFRunLoopStop(CFRunLoopRef);
#define os_log_info(...) ((void)0)
#define os_log_debug(...) ((void)0)
