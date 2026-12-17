// SPDX-License-Identifier: GPL-3.0-or-later
// Supply the nested desktop's handler for ordinary web links. Keep explicit
// application choices, files, mixed requests and standalone sessions on LS.
#include <LaunchServices/LaunchServices.h>
#include <LaunchServices/LaunchServicesPriv.h>
#include <CarbonCore/MacErrors.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <string.h>
#include <stdlib.h>

static int isWeb(CFURLRef url) {
    CFStringRef scheme = url ? CFURLCopyScheme(url) : NULL;
    if (!scheme) return 0;
    int yes = CFStringCompare(scheme, CFSTR("https"), kCFCompareCaseInsensitive) == 0 ||
              CFStringCompare(scheme, CFSTR("http"), kCFCompareCaseInsensitive) == 0;
    CFRelease(scheme);
    return yes;
}

OSStatus MCOpen(const LSLaunchURLSpec *spec, CFArrayRef argv, CFDictionaryRef env,
                CFURLRef *outURL, pid_t *outPID) {
    const char *path = getenv("MACNCHEEZ_URL_SOCKET");
    CFIndex count = spec && spec->itemURLs ? CFArrayGetCount(spec->itemURLs) : 0;
    if (!path || !*path || count != 1 || spec->appURL ||
        !isWeb(CFArrayGetValueAtIndex(spec->itemURLs, 0))) {
        return _LSOpenFromURLSpecWithParameters(spec, argv, env, outURL, outPID);
    }
    if (outURL) *outURL = NULL;
    if (outPID) *outPID = 0;
    struct sockaddr_un addr = {.sun_family=AF_UNIX};
    if (strlen(path) >= sizeof(addr.sun_path)) return paramErr;
    strcpy(addr.sun_path, path);
    addr.sun_len = sizeof(addr);
    CFURLRef url = CFArrayGetValueAtIndex(spec->itemURLs, 0);
    CFStringRef text = CFURLGetString(url);
    char data[8193];
    if (!CFStringGetCString(text, data, sizeof(data), kCFStringEncodingUTF8)) return paramErr;
    const size_t size = strlen(data);
    int descriptor = socket(AF_UNIX, SOCK_DGRAM, 0);
    if (descriptor < 0) return kLSServerCommunicationErr;
    ssize_t sent = sendto(descriptor, data, size, MSG_DONTWAIT,
                          (struct sockaddr *)&addr, sizeof(addr));
    close(descriptor);
    return sent == (ssize_t)size ? noErr : kLSServerCommunicationErr;
}

OSStatus LSOpenFromURLSpec(const LSLaunchURLSpec *spec, CFURLRef *outURL) {
    return MCOpen(spec, NULL, NULL, outURL, NULL);
}
