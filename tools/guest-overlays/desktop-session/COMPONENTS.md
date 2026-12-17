# Tahoe component inventory

This is a directory comparison for planning compatibility work. A matching path says nothing about whether an app launches, a framework implements its APIs or a preference works. The MacnCheez shell, catalog and per-user installations live outside the base guest tree and are excluded.

## Reproduce the comparison

Use the original Tahoe 25G429 InstallAssistant.pkg or a local `AssetData/post.bom` from the MacSoftwareUpdate ZIP inside the installer’s `SharedSupport.dmg`. For this exact installer the reader checks its length and the compressed receipt hash before decompression. It reads a single extent without mounting the image. This is a receipt check only. The reader uses Python 3 and the standard library. Run from this directory against an installed guest root, outside a running prefix.

```sh
guest="$MACNCHEEZ_ROOT/runtime/opt/darling/libexec/darling"
python3 inventory.py /path/to/InstallAssistant.pkg "$guest"
python3 inventory.py /path/to/post.bom "$guest" --json
TAHOE_25G429_BOM=/path/to/post.bom python3 -m unittest -v test_inventory
```

The optional integration test checks the exact receipt hash. Unset the variable to run just the synthetic tests. The JSON report lists the common, installer-only and guest-only paths. Symlinks and ordinary files are excluded, even if they have bundle suffixes. The reader expects a BOMStore v1 Paths tree with a dot root and parent directories listed before their children. It never uses installer path strings to access files.

## Measured baseline

The reference was the [Apple-hosted installer](https://swcdn.apple.com/content/downloads/41/14/142-74223-A_H5G5MXYK6W/pda2h5x998ukm40i2pciefgiko6caf3llw/InstallAssistant.pkg) for macOS Tahoe 26.7.4, build 25G429. The local comparison used the MacnCheez runtime accompanying `340818dcc` on x86-64 CachyOS rolling with Python 3.14.10. The receipt contained 486,603 entries. The comparison counts directories by suffix, including nested helpers. Rows for specific locations count only their immediate children and overlap with the totals.

| Directory group | Installer | Guest | Exact path matches |
| --- | ---: | ---: | ---: |
| All `.app` | 319 | 8 | 3 |
| All `.framework` | 3,038 | 332 | 308 |
| All `.prefPane` | 52 | 5 | 4 |
| All `.appex` | 549 | 0 | 0 |
| `/System/Applications` apps | 46 | 0 | 0 |
| `/System/Applications/Utilities` apps | 19 | 0 | 0 |
| `/System/Library/CoreServices` apps | 117 | 3 | 3 |
| `/System/Library/Frameworks` frameworks | 296 | 147 | 139 |
| `/System/Library/PrivateFrameworks` frameworks | 2,196 | 146 | 139 |
| `/System/Library/PreferencePanes` panes | 40 | 5 | 4 |
| `/System/Library/ExtensionKit/Extensions` extensions | 241 | 0 | 0 |
| `/System/Applications/System Settings.app/Contents/PlugIns` extensions | 2 | 0 | 0 |

The three shared app paths are Finder, DiskImageMounter and Installer under CoreServices. TextEdit, Chess and Console also have matching names under the guest’s `/Applications` tree. They use different paths in the installer.

This receipt has no directory named `Safari.app`. A receipt alone cannot establish what a completed installation or a subsequent update provides. The [MacnCheez browser](README.md#web-links-and-browsing) uses WebKitGTK independently of the Apple installer.

### Desktop components to compare

- `/System/Library/CoreServices` contains `Finder.app`, `Dock.app`, `WindowManager.app`, `SystemUIServer.app`, `Spotlight.app`, `ControlCenter.app` and `NotificationCenter.app`.
- `/System/Applications` contains `Apps.app`, `Mission Control.app`, `App Store.app` and `System Settings.app`.
- `/System/Library/ExtensionKit/Extensions` includes `Appearance.appex`, `DesktopSettings.appex`, `ControlCenterSettings.appex`, `KeyboardSettings.appex`, `MouseExtension.appex` and `Wallpaper.appex`. The directory also includes widgets and other extensions. Its count cannot be read as a count of settings pages.

## Provenance

The inventory uses installer metadata and the [public BOMStore format description](https://reverseengineering.wiki/index.php/Format%3ABOM_%28Bill_of_Materials_store%29). The tests construct their own example records. No Apple executables, resources or source code were used for this comparison. The installer hash identifies the entire reference download.

| Metadata | SHA-256 |
| --- | --- |
| `InstallAssistant.pkg` | `0a41b45d312ba13ea9bc0face1d31af8161f55f86d78f189fbc1ff81c34df213` |
| `os.xml` | `69aa988420ca2907f2a97ba9e7344f93a261a49ee25edb595ef8285e32c090a2` |
| `AssetData/post.bom` in `176d747202d960bf2a6d19354c8a35a73468455a.zip` | `cbcb9e89e346e496da12586466b134680a679804d90e19ab24e1d32198dee88a` |
