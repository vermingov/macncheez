# iTerm appearance and plain paste

The context menu creates a Paste item without setting its tag. Cocotron gives newly created menu items tag −1. The original iTerm 0.11 code treated every nonzero tag as a request to add backslashes. In the Edit menu, only **Paste With Escape** uses tag 1. The overlay checks for that exact tag.

On the default Wayland mapping, Super sends Command and Alt sends Option. **Edit → Paste**, Super+V and the context menu should paste plain text. **Paste With Escape** and Super+Alt+V should keep their explicit escaping behavior.

With the desktop appearance enabled, the default black-on-white or white-on-black profile follows AppKit appearance changes. The session adapts its background, text, bold text, cursor and selection without writing profile colors. Named custom profiles, custom background images and nonneutral foreground or background pairs keep their settings. Standalone sessions leave the feature off.

## Build and test

Use the MacnCheez build environment with the guest SDK and frameworks, Clang, ld64.lld, llvm-lipo, patch, headless Sway and D-Bus. The script uses the two source submodules pinned by this checkout.

| Source | Revision |
| --- | --- |
| [darling-iterm](https://github.com/darlinghq/darling-iterm/tree/30ee3ecc303fadc58ec32a0b951b82ce851a0a85) | `30ee3ecc303fadc58ec32a0b951b82ce851a0a85` |
| [darling-ncurses](https://github.com/darlinghq/darling-ncurses/tree/8aab5f656c0f7a655180a4a4090d560d4e4f1b5d) | `8aab5f656c0f7a655180a4a4090d560d4e4f1b5d` |

From the repository root with these submodules populated, run

```sh
ITERM_SRC="$PWD/src/external/iterm" NCURSES_SRC="$PWD/src/external/ncurses" \
    tools/guest-overlays/desktop/iterm/build-iterm /path/to/staging
```

The script also accepts `MACNCHEEZ_ROOT`, `DARLING_SRC`, `DARLING_BUILD` and `DARLING_ROOT` like the other desktop overlays. It patches a temporary copy of PTYSession.m. The x86_64 regression test loads the real Edit menu, dispatches both keyboard shortcuts, builds the terminal view's context menu and checks the nil-sender path used for middle-click clipboard paste. It runs in a disposable prefix on a private display. Capturing the output bytes in memory avoids starting a shell or running clipboard contents.

On success the output is a universal x86_64 and arm64 `iTerm` executable. It corresponds to `Applications/Utilities/iTerm.app/Contents/MacOS/iTerm` under the guest root. The script leaves the installed bundle and original source files unchanged.
