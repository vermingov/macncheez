# ARM64 guest displays and Spaces

This experiment uses the existing Cocotron window server in a separate runtime. It does not activate a new desktop or modify the source stage.

## Build and test

Start with the [experimental framework stage](../README.md#experimental-frameworks). Set `MACNCHEEZ_ARM64_RUNTIME` to its absolute runtime path. Use the same configured Darling checkout, SDK and pinned Cocotron submodule. Rebuild the [ARM64 loader](../../arm64/README.md) with Wayland support and the atomic file operations in this revision. Set `MACNCHEEZ_ARM64_BUILD` to that loader build so the script verifies its checksums and installs it into the new clone. If omitted, the source stage must already carry the updated loader.

```sh
./build-spaces
```

The script prints the directory of a fresh clone under `$MACNCHEEZ_ROOT/build`. Set `MACNCHEEZ_SPACES_WORKDIR` to an existing absolute directory on a filesystem that supports execution and guest prefixes to build elsewhere. Allow space for a full copy of the input stage and enough filesystem metadata for its files. The clone retains the original non-ARM64 slices of the three edited frameworks.

The fixture uses two displays and a window crossing the seam. It checks fullscreen entry and restoration, hidden windows, duplicates, unknown IDs, display choice and immutable snapshots. The headless check uses a private Sway compositor, two real Wayland outputs, a new CoreGraphics window, two connections and guest preferences. It verifies an atomic file replacement and a failed replacement, then reads a changed symbolic shortcut in another process and restores it. Run the latter check again with the printed runtime path.

```sh
MACNCHEEZ_ARM64_RUNTIME=/absolute/path/to/runtime ../../arm64/check-guest spaces
```

## Contracts and limitations

- ColorSync maps nonzero backend display numbers to guest UUIDs. Identity lasts as long as that backend ID. The UUID does not contain monitor hardware information.
- SkyLight reads the existing guest connection and window primitives. The CoreGraphics compatibility entry points forward to SkyLight. Each display has a regular desktop and can have additional visible fullscreen windows. Display selection uses overlapping area. The frontmost visible normal window selects the active display, with the primary as fallback. Space queries cover this connection only. They neither enumerate Linux workspaces nor implement Mission Control transitions.
- Window lists use boxed numbers. Queries support current, other and all spaces with selectors 5, 6 and 7. Other undocumented flags have no dedicated behavior. The optional backing-location key is exported without asserting that a window occupies video memory.
- The background-event mask stores a per-connection preference. It does not deliver host input. The gesture submask is a **test-only inference** based on the related mask and requires an explicit `MACNCHEEZ_EXPERIMENTAL_GESTURE_MASK=1 ./build-spaces` in an isolated build. The argument widths, return convention and event behavior remain unverified on macOS. Neither mask changes input permissions.

The isolated test with the gesture option resolved all twelve CGS imports in the installed ARM64 Raycast 2.18 executable. The subsequent MapKit dependency, `MKGeocodingRequest`, is covered by the separate [framework experiments](../services/). This is a loader result only. It does not show that the application called the gesture setter or reached a working UI.

## Evidence

Independent observations of [desktop records](https://github.com/michaeltorbert/spaces-manager), [Space identifiers and types](https://github.com/cehbz/spacekit/blob/main/macos-spaces-research.md), [window membership](https://github.com/lwouis/alt-tab-macos/issues/447), [Space selection](https://github.com/Hammerspoon/hammerspoon/blob/master/extensions/spaces/libspaces.m) and [SkyLight clients](https://github.com/asmvik/yabai/blob/master/src/misc/extern.h) informed these queries. The [event declarations](https://github.com/NUIKit/CGSInternal/blob/master/CGSEvent.h) and [gesture symbol inventory](https://github.com/NUIKit/CGSInternal/issues/3) provide different levels of evidence. The inventory establishes names only. Apple documents [display UUID creation](https://developer.apple.com/documentation/colorsync/cgdisplaycreateuuidfromdisplayid(_:)), [reverse mapping](https://developer.apple.com/documentation/colorsync/cgdisplaygetdisplayidfromuuid(_:)) and the [optional backing key](https://developer.apple.com/documentation/coregraphics/kcgwindowbackinglocationvideomemory).
