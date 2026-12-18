// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#import <CFNetwork/NSCFURLSession.h>
#import <objc/runtime.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#include <errno.h>

// Implement the file transport at the same boundary as Darling's curl transport.
// The existing task owns the delegate queue, byte counters and response decisions.
@interface __NSCFURLSessionDataTask (Transport)
- (void)_startTransferWithRequest:(NSURLRequest *)request;
- (void)_updatePause;
- (void)_abortTransfer;
- (void)_deliverResponse:(NSURLResponse *)response;
- (void)_deliverData:(NSData *)data;
- (NSError *)_errorWithCode:(NSInteger)code description:(NSString *)description;
- (void)_finishWithError:(NSError *)error;
@end

static const char fileKey;
static NSString *mediaType(NSString *extension) {
    NSDictionary *types = @{
        @"html" : @"text/html",
        @"htm" : @"text/html",
        @"css" : @"text/css",
        @"js" : @"text/javascript",
        @"mjs" : @"text/javascript",
        @"json" : @"application/json",
        @"txt" : @"text/plain",
        @"xml" : @"application/xml",
        @"svg" : @"image/svg+xml",
        @"png" : @"image/png",
        @"jpg" : @"image/jpeg",
        @"jpeg" : @"image/jpeg",
        @"webp" : @"image/webp",
        @"gif" : @"image/gif",
        @"ico" : @"image/x-icon",
        @"pdf" : @"application/pdf",
        @"wasm" : @"application/wasm",
        @"woff" : @"font/woff",
        @"woff2" : @"font/woff2",
        @"ttf" : @"font/ttf",
        @"otf" : @"font/otf"
    };
    return [types objectForKey:extension.lowercaseString] ?: @"application/octet-stream";
}

@implementation __NSCFURLSessionDataTask (LocalFiles)
+ (void)load {
    method_exchangeImplementations(class_getInstanceMethod(self, @selector(_startTransferWithRequest:)),
                                   class_getInstanceMethod(self, @selector(mc_startRequest:)));
    method_exchangeImplementations(class_getInstanceMethod(self, @selector(_updatePause)),
                                   class_getInstanceMethod(self, @selector(mc_updatePause)));
    method_exchangeImplementations(class_getInstanceMethod(self, @selector(_abortTransfer)),
                                   class_getInstanceMethod(self, @selector(mc_abort)));
}

- (void)mc_abort {
    objc_setAssociatedObject(self, &fileKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self mc_abort];
}

- (void)mc_readFile {
    NSFileHandle *handle = objc_getAssociatedObject(self, &fileKey);
    if (!handle || _finished || _awaitingDisposition)
        return;
    unsigned char buffer[32768];
    while (self.state == NSURLSessionTaskStateRunning) {
        ssize_t size = read(handle.fileDescriptor, buffer, sizeof(buffer));
        if (size < 0 && errno == EINTR)
            continue;
        if (size <= 0) {
            objc_setAssociatedObject(self, &fileKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [self _finishWithError:size ? [self _errorWithCode:NSURLErrorCannotOpenFile
                                                   description:@"File read failed"]
                                        : nil];
            return;
        }
        @autoreleasepool {
            [self _deliverData:[NSData dataWithBytes:buffer length:size]];
        }
    }
}

- (void)mc_updatePause {
    if (objc_getAssociatedObject(self, &fileKey))
        [self mc_readFile];
    else
        [self mc_updatePause];
}

- (void)mc_startRequest:(NSURLRequest *)request {
    NSURL *url = request.URL;
    if (!url.isFileURL || _redirectCount || !_originalRequest.URL.isFileURL) {
        [self mc_startRequest:request];
        return;
    }
    if (_finished)
        return;
    NSString *host = url.host;
    NSString *path = url.path;
    if ((host.length && ![host.lowercaseString isEqual:@"localhost"]) || url.user || url.password ||
        url.port || !path.isAbsolutePath || ![request.HTTPMethod isEqual:@"GET"]) {
        [self _finishWithError:[self _errorWithCode:NSURLErrorUnsupportedURL
                                        description:@"Expected local file GET"]];
        return;
    }
    struct stat status = {0};
    const char *name = path.fileSystemRepresentation;
    if (!name || [path rangeOfString:[NSString stringWithCharacters:(unichar[]){0} length:1]].length) {
        [self _finishWithError:[self _errorWithCode:NSURLErrorBadURL description:@"Invalid file path"]];
        return;
    }
    int fd = open(name, O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOCTTY);
    if (fd < 0 || fstat(fd, &status) || !S_ISREG(status.st_mode)) {
        NSInteger code = NSURLErrorCannotOpenFile;
        if (fd >= 0) {
            if (S_ISDIR(status.st_mode))
                code = NSURLErrorFileIsDirectory;
            close(fd);
        } else if (errno == ENOENT || errno == ENOTDIR)
            code = NSURLErrorFileDoesNotExist;
        else if (errno == EACCES || errno == EPERM)
            code = NSURLErrorNoPermissionsToReadFile;
        [self _finishWithError:[self _errorWithCode:code description:@"Cannot open local file"]];
        return;
    }
    NSFileHandle *handle = [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];
    if (!handle) {
        close(fd);
        [self _finishWithError:[self _errorWithCode:NSURLErrorCannotOpenFile
                                        description:@"Cannot create file handle"]];
        return;
    }
    objc_setAssociatedObject(self, &fileKey, handle, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSURLResponse *response = [[NSURLResponse alloc] initWithURL:url
                                                        MIMEType:mediaType(path.pathExtension)
                                           expectedContentLength:status.st_size
                                                textEncodingName:nil];
    [self _deliverResponse:response];
    [self mc_readFile];
}
@end
