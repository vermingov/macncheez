// SPDX-License-Identifier: GPL-3.0-or-later
// Supply the nested desktop's handler for ordinary web links. Keep explicit
// application choices, files, mixed requests and standalone sessions on LS.
#include <LaunchServices/LaunchServices.h>
#include <LaunchServices/LaunchServicesPriv.h>
#include <CarbonCore/MacErrors.h>
#include <dlfcn.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <string.h>
#include <stdlib.h>

// LSBase is a dependency of this re-export and stays mapped. Search only
// that image so an unhandled request cannot recurse into our overrides.
static void *baseSymbol(const char *symbol) {
    void *base = dlopen(LS_BASE_PATH, RTLD_LAZY | RTLD_NOLOAD | RTLD_FIRST);
    if (!base) return NULL;
    void *result = dlsym(base, symbol);
    dlclose(base);
    return result;
}

static int webScheme(CFStringRef scheme) {
    return scheme && (CFStringCompare(scheme, CFSTR("https"), kCFCompareCaseInsensitive) == 0 ||
                      CFStringCompare(scheme, CFSTR("http"), kCFCompareCaseInsensitive) == 0);
}

static int isWeb(CFURLRef url) {
    CFStringRef scheme = url ? CFURLCopyScheme(url) : NULL;
    if (!scheme) return 0;
    int yes = webScheme(scheme);
    CFRelease(scheme);
    return yes;
}

// The desktop validates the chosen HTTP(S) application before launch. Read its
// real metadata without installing it into each caller's persistent LS database.
static CFURLRef copyBrowser(CFStringRef *outID) {
    const char *path = getenv("MACNCHEEZ_WEB_BUNDLE");
    const char *socket = getenv("MACNCHEEZ_URL_SOCKET");
    const char prefix[] = "/Volumes/SystemRoot/";
    if (!socket || !*socket || !path || strncmp(path, prefix, sizeof(prefix) - 1)) return NULL;
    CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)path, strlen(path), true);
    CFBundleRef app = url ? CFBundleCreate(NULL, url) : NULL;
    CFStringRef identifier = app ? CFBundleGetIdentifier(app) : NULL;
    if (!identifier || CFGetTypeID(identifier) != CFStringGetTypeID() || !CFStringGetLength(identifier)) {
        if (url) CFRelease(url);
        url = NULL;
    } else if (outID) {
        *outID = CFRetain(identifier);
    }
    if (app) CFRelease(app);
    return url;
}

CFStringRef LSCopyDefaultHandlerForURLScheme(CFStringRef scheme) {
    CFStringRef identifier = NULL;
    CFURLRef url = webScheme(scheme) ? copyBrowser(&identifier) : NULL;
    if (url) {
        CFRelease(url);
        return identifier;
    }
    __typeof__(&LSCopyDefaultHandlerForURLScheme) original = baseSymbol("LSCopyDefaultHandlerForURLScheme");
    return original ? original(scheme) : NULL;
}

CFURLRef LSCopyDefaultApplicationURLForURL(CFURLRef url, LSRolesMask role, CFErrorRef *error) {
    CFURLRef browser = isWeb(url) ? copyBrowser(NULL) : NULL;
    if (browser) {
        if (error) *error = NULL;
        return browser;
    }
    __typeof__(&LSCopyDefaultApplicationURLForURL) original = baseSymbol("LSCopyDefaultApplicationURLForURL");
    return original ? original(url, role, error) : NULL;
}

static OSStatus returnBrowser(CFURLRef browser, FSRef *ref, CFURLRef *app) {
    OSStatus status = !ref || CFURLGetFSRef(browser, ref) ? noErr : fnfErr;
    if (status == noErr && app) *app = browser;
    else CFRelease(browser);
    return status;
}

OSStatus LSGetApplicationForURL(CFURLRef url, LSRolesMask role, FSRef *ref, CFURLRef *app) {
    CFURLRef browser = isWeb(url) ? copyBrowser(NULL) : NULL;
    if (browser) return returnBrowser(browser, ref, app);
    __typeof__(&LSGetApplicationForURL) original = baseSymbol("LSGetApplicationForURL");
    return original ? original(url, role, ref, app) : kLSServerCommunicationErr;
}

// NSWorkspace may resolve the scheme's bundle identifier in a separate call.
OSStatus LSFindApplicationForInfo(OSType creator, CFStringRef identifier, CFStringRef name,
                                  FSRef *ref, CFURLRef *app) {
    if (identifier && !name && creator == kLSUnknownCreator) {
        CFStringRef actual = NULL;
        CFURLRef browser = copyBrowser(&actual);
        if (browser) {
            int match = CFStringCompare(identifier, actual, kCFCompareCaseInsensitive) == 0;
            CFRelease(actual);
            if (match) return returnBrowser(browser, ref, app);
            CFRelease(browser);
        }
    }
    __typeof__(&LSFindApplicationForInfo) original = baseSymbol("LSFindApplicationForInfo");
    return original ? original(creator, identifier, name, ref, app) : kLSServerCommunicationErr;
}

CFArrayRef LSCopyApplicationURLsForURL(CFURLRef url, LSRolesMask role) {
    __typeof__(&LSCopyApplicationURLsForURL) original = baseSymbol("LSCopyApplicationURLsForURL");
    CFArrayRef apps = original ? original(url, role) : NULL;
    CFURLRef browser = isWeb(url) ? copyBrowser(NULL) : NULL;
    if (!browser) return apps;
    CFMutableArrayRef result = apps ? CFArrayCreateMutableCopy(NULL, 0, apps) :
                                      CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    if (apps) CFRelease(apps);
    if (!CFArrayContainsValue(result, CFRangeMake(0, CFArrayGetCount(result)), browser))
        CFArrayInsertValueAtIndex(result, 0, browser);
    CFRelease(browser);
    return result;
}

// A caller can resolve the default browser first and then open explicitly
// with that same bundle. Keep any other explicit choice with Launch Services.
static int desktopTarget(CFURLRef target) {
    if (!target) return 1;
    CFURLRef browser = copyBrowser(NULL);
    if (!browser) return 0;
    CFStringRef expected = CFURLCopyFileSystemPath(browser, kCFURLPOSIXPathStyle);
    CFStringRef scheme = CFURLCopyScheme(target);
    CFStringRef requested = scheme && CFEqual(scheme, CFSTR("file"))
        ? CFURLCopyFileSystemPath(target, kCFURLPOSIXPathStyle) : NULL;
    if (scheme) CFRelease(scheme);
    int match = expected && requested && CFEqual(expected, requested);
    if (expected) CFRelease(expected);
    if (requested) CFRelease(requested);
    CFRelease(browser);
    return match;
}

OSStatus _LSOpenFromURLSpecWithParameters(const LSLaunchURLSpec *spec, CFArrayRef argv,
                                         CFDictionaryRef env, CFURLRef *outURL, pid_t *outPID) {
    const char *path = getenv("MACNCHEEZ_URL_SOCKET");
    CFIndex count = spec && spec->itemURLs ? CFArrayGetCount(spec->itemURLs) : 0;
    if (!path || !*path || count != 1 || !desktopTarget(spec->appURL) ||
        !isWeb(CFArrayGetValueAtIndex(spec->itemURLs, 0))) {
        __typeof__(&_LSOpenFromURLSpecWithParameters) original = baseSymbol("_LSOpenFromURLSpecWithParameters");
        return original ? original(spec, argv, env, outURL, outPID) : kLSServerCommunicationErr;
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
    if (sent != (ssize_t)size) return kLSServerCommunicationErr;
    if (outURL) *outURL = copyBrowser(NULL);
    return noErr;
}

OSStatus LSOpenFromURLSpec(const LSLaunchURLSpec *spec, CFURLRef *outURL) {
    return _LSOpenFromURLSpecWithParameters(spec, NULL, NULL, outURL, NULL);
}
