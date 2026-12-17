# Preview menu lifecycle

Run in a disposable guest with a working AppKit display. These tests use
manual reference counting. The web view test needs the real WebKit build.

```sh
clang -fno-objc-arc -framework Foundation -framework AppKit -framework QuickLookUI menu.m -o menu
clang -fno-objc-arc -framework Foundation -framework AppKit -framework WebKit webview-close.m -o webview-close
./menu
./webview-close
```

The menu test checks both framework paths, class lookup, a delegate-backed
preview and reentrant close. The web view test creates and releases a local
HTML view without linking QuickLookUI directly. WebKit resolves the preview
menu class when tearing down its immediate action controller, even if a
preview was never opened.

The selectors used here come from the open WebKit
[Quick Look declarations](https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebCore/PAL/pal/spi/mac/QuickLookMacSPI.h)
and [immediate action controller](https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebKit/UIProcess/mac/WKImmediateActionController.mm).
The implementation uses the existing preview panel for both styles.
Popover positioning and interactive animations remain unsupported.
