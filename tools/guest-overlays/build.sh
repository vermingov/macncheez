#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build against a private, stopped x86-64 Darling prefix. Run from the
# directory containing the runtime, guest launcher and persistent build cache.
set -euo pipefail
src=$(cd "$(dirname "$0")" && pwd)
# Stage this optional framework in isolation. Never stop a running prefix.
if [[ ${1:-} == --layer-transparency ]]; then
    exec "$src/desktop/build-layer-transparency"
fi
root="$PWD/runtime/opt/darling/libexec/darling"
swift=/usr/lib/swift
frameworks=/System/Library/Frameworks
[[ -d "$root$swift" && -x ./darling && -x ./stop ]] || {
    echo 'Expected private runtime, darling and stop in the current directory.' >&2
    exit 1
}
mkdir -p build
./stop
trap './stop' EXIT
cc=(clang -target x86_64-apple-macos26.4 -Wall -Werror -c)
objc=("${cc[@]}" -fblocks -fobjc-arc)
ld=(ld64.lld -arch x86_64 -no_objc_relative_method_lists -no_fixup_chains
    -platform_version macos 26.4 26.4 -syslibroot "$root"
    -L"$root/usr/lib" -F"$root$frameworks" -lSystem)
ldobjc=("${ld[@]}" -lobjc -framework Foundation)

# Keep the nightly as the base for every rebuild. Give its slice a unique
# install name so the new library can reexport it without a dependency cycle.
base_library() {
    local original=$1 base=$2 backup=build/$3.original
    if [[ ! -e $backup ]]; then
        [[ ! -e "$root$base" ]] || { echo "Missing backup $backup" >&2; exit 1; }
        cp "$root$original" "$backup"
    fi
    local slice=build/${base##*/}
    llvm-lipo -thin x86_64 "$backup" -output "$slice"
    timeout -s KILL 30 ./darling shell /usr/bin/install_name_tool -id "$base" "$slice" </dev/null
    ./stop
    install -m 644 "$slice" "$root$base"
}

sample() {
    local fw=$frameworks/CoreMedia.framework/Versions/A
    local lib=$swift/libswiftCoreMedia.dylib base=$swift/libCoreMediaBase.dylib
    local media=(-framework CoreMedia -framework CoreFoundation -lobjc -L"$root$swift" -lswiftCore -lswiftFoundation -lswiftCoreAudio)
    local model=build/media-modules
    mkdir -p "$model"
    local frontend=("$src/swift-darwin" -I "$src/modules" -I "$model")
    for name in Foundation CoreAudio; do
        "${frontend[@]}" -compile-module-from-interface -module-name "$name" \
            "$src/interfaces/$name.swiftinterface" -o "$model/$name.swiftmodule"
    done
    frontend+=(-emit-object -parse-as-library)
    "${frontend[@]}" -module-name CoreMedia -emit-module-path build/CoreMedia.swiftmodule \
        "$src/Media.swift" -o build/Media.o
    "${frontend[@]}" -I build -module-name GuestTest "$src/test-format.swift" -o build/TestFormat.o
    "${cc[@]}" "$src/test-sample.c" -o build/test-sample.o
    "${cc[@]}" -I"$src/modules" -DDARLING_STANDALONE_OVERLAY \
        "$src/../../src/frameworks/CoreMedia/src/CMBlockBufferReplace.c" -o build/Replace.o
    local d=$src/../../src/frameworks/CoreMedia
    "${cc[@]}" -DDARLING_STANDALONE_OVERLAY -I"$src" "$d/src/CMSamplePCM.c" -o build/SamplePCM.o
    "${cc[@]}" -DDARLING_STANDALONE_OVERLAY -I"$src" "$d/src/CMSampleOperations.c" -o build/SampleOps.o
    "${objc[@]}" -I"$d/src" "$src/SampleMethods.m" -o build/SampleMethods.o
    "${cc[@]}" -I"$src/modules" -DDARLING_STANDALONE_OVERLAY "$d/src/CMBlockReference.c" -o build/BlockReference.o
    local entry=(-I"$src" -I"$d/include" -DDARLING_STANDALONE_OVERLAY -nostdlibinc)
    "${cc[@]}" "${entry[@]}" "$d/src/CMFormatDescriptionBridge.c" -o build/Description.o
    "${cc[@]}" "${entry[@]}" "$src/test-description.c" -o build/test-description.o
    base_library "$fw/CoreMedia" "$fw/CoreMediaBase" CoreMedia
    "${ld[@]}" -dylib -install_name "$fw/CoreMedia" -compatibility_version 1.0 \
        -current_version 1.0 build/Replace.o build/BlockReference.o build/Description.o build/SampleOps.o build/SamplePCM.o -framework CoreFoundation \
        -reexport_library "$root$fw/CoreMediaBase" -o build/CoreMedia
    install -m 644 build/CoreMedia "$root$fw/CoreMedia"
    "${ld[@]}" build/test-description.o -framework CoreMedia -framework CoreFoundation -o build/test-description
    base_library "$lib" "$base" swiftCoreMedia
    "${ld[@]}" -dylib -install_name "$lib" -compatibility_version 1.0 \
        build/Media.o build/SampleMethods.o -framework Foundation "${media[@]}" -reexport_library "$root$base" -o build/libswiftCoreMedia.dylib
    "${ld[@]}" -framework CoreVideo build/test-sample.o build/TestFormat.o "${media[@]}" build/libswiftCoreMedia.dylib -o build/test-sample
    install -m 644 build/libswiftCoreMedia.dylib "$root$lib"
}

midi() {
    local fw=$frameworks/CoreMIDI.framework/Versions/A
    "${objc[@]}" "$src/midi/Events.m" -o build/MIDIEvents.o
    "${objc[@]}" "$src/midi/test-events.m" -o build/test-midi.o
    base_library "$fw/CoreMIDI" "$fw/CoreMIDIBase" CoreMIDI
    "${ldobjc[@]}" -dylib -install_name "$fw/CoreMIDI" -compatibility_version 1.0 -current_version 69.0 \
        build/MIDIEvents.o -reexport_library "$root$fw/CoreMIDIBase" -o build/CoreMIDI
    install -m644 build/CoreMIDI "$root$fw/CoreMIDI"
    "${ldobjc[@]}" build/test-midi.o -framework CoreMIDI -o build/test-midi
}

services() {
    local fw=$frameworks/CFNetwork.framework/Versions/A
    base_library "$fw/CFNetwork" "$fw/CFNetworkBase" CFNetwork
    # Preserve the existing upward Foundation dependency and reexport only
    # these classes. The host LLD ignores both of those ld64 options.
    timeout -s KILL 20 ./darling shell /usr/bin/ld -syslibroot "$root" -arch x86_64 \
        -dylib -macosx_version_min 10.15 -install_name "$fw/CFNetwork" \
        -compatibility_version 1.0 -current_version 807.0.4 -reexport_library "$root$fw/CFNetworkBase" \
        -upward_library "$root$frameworks/Foundation.framework/Versions/C/Foundation" \
        -reexported_symbols_list "$src/foundation/net-services.exports" \
        "$root/usr/lib/libSystem.B.dylib" -o "$PWD/build/CFNetwork" </dev/null
    ./stop
    install -m644 build/CFNetwork "$root$fw/CFNetwork"
    "${objc[@]}" "$src/foundation/test-services.m" -o build/test-services.o
    "${ldobjc[@]}" build/test-services.o -o build/test-services
}

keys() {
    local name fw version
    local deps=()
    for name in UserNotifications MediaPlayer AuthenticationServices; do
        fw=$frameworks/$name.framework/Versions/A
        version=1.0
        if [[ $name == AuthenticationServices ]]; then version=614.3.7; fi
        "${objc[@]}" "$src/keys/$name.m" -o "build/$name.o"
        base_library "$fw/$name" "$fw/${name}Base" "$name"
        "${ldobjc[@]}" -dylib -install_name "$fw/$name" -compatibility_version 1.0 \
            -current_version "$version" "build/$name.o" -reexport_library "$root$fw/${name}Base" -o "build/$name"
        install -m644 "build/$name" "$root$fw/$name"
        deps+=(-framework "$name")
    done
    "${objc[@]}" "$src/keys/test-keys.m" -o build/test-keys.o
    "${ldobjc[@]}" build/test-keys.o "${deps[@]}" -o build/test-keys
}

content() {
    local d=$src/content name obj fw
    for name in Accessibility LocalAuthenticationEmbeddedUI; do
        fw=$frameworks/$name.framework
        local deps=()
        if [[ $name == Accessibility ]]; then
            obj=Content
        else
            obj=AuthenticationView
            deps=(-framework AppKit -framework LocalAuthentication)
        fi
        "${objc[@]}" "$d/$obj.m" -o "build/$obj.o"
        "${ldobjc[@]}" -dylib -install_name "$fw/Versions/A/$name" -compatibility_version 1.0 \
            -current_version 1.0 "build/$obj.o" "${deps[@]}" -o "build/$name"
        mkdir -p "$root$fw/Versions/A"
        install -m644 "build/$name" "$root$fw/Versions/A/$name"
        ln -sfn A "$root$fw/Versions/Current"
        ln -sfn "Versions/Current/$name" "$root$fw/$name"
    done
    "${objc[@]}" "$d/test-content.m" -o build/test-content.o
    "${ldobjc[@]}" -framework Accessibility -framework LocalAuthenticationEmbeddedUI \
        -framework AppKit -framework LocalAuthentication build/test-content.o -o build/test-content
}

intents() {
    local fw=$frameworks/Intents.framework
    mkdir -p "$root$fw/Versions/A"
    "${objc[@]}" "$src/Intents.m" -o build/Intents.o
    "${ldobjc[@]}" -dylib -install_name "$fw/Versions/A/Intents" \
        -compatibility_version 1.0 -current_version 1.0 build/Intents.o -o build/Intents
    install -m 644 build/Intents "$root$fw/Versions/A/Intents"
    ln -sfn A "$root$fw/Versions/Current"
    ln -sfn Versions/Current/Intents "$root$fw/Intents"
    "${objc[@]}" "$src/test-intents.m" -o build/test-intents.o
    "${ldobjc[@]}" build/test-intents.o -framework Intents -o build/test-intents
}

sink() {
    local fw=$frameworks/AVFAudio.framework/Versions/A
    base_library "$fw/AVFAudio" "$fw/AVFAudioBase" AVFAudio
    "${objc[@]}" -I"$src" -DDARLING_STANDALONE_OVERLAY \
        "$src/../../src/frameworks/AVFAudio/src/AVAudioSinkNode.m" -o build/Sink.o
    local audio=$src/../../src/frameworks/AVFAudio
    local appcc=("${objc[@]}" -I"$src" -I"$audio/include" -DDARLING_STANDALONE_OVERLAY)
    "${appcc[@]}" "$audio/src/AVAudioApplication.m" -o build/Application.o
    "${appcc[@]}" "$src/test-application.m" -o build/test-application.o
    "${ldobjc[@]}" -dylib -install_name "$fw/AVFAudio" -compatibility_version 1.0 \
        -current_version 2.0 build/Sink.o build/Application.o -framework CoreFoundation -reexport_library "$root$fw/AVFAudioBase" -o build/AVFAudio
    install -m 644 build/AVFAudio "$root$fw/AVFAudio"
    "${ldobjc[@]}" build/test-application.o -framework AVFAudio -o build/test-application
    "${objc[@]}" "$src/test-sink.m" -o build/test-sink.o
    "${ldobjc[@]}" build/test-sink.o -framework AVFAudio -o build/test-sink
}

writer() {
    local fw=$frameworks/AVFoundation.framework/Versions/A
    local d=$src/../../src/frameworks/AVFoundation
    local flags=(-I"$d/include" -I"$d/src" -I"$src" -Ibuild -DDARLING_STANDALONE_OVERLAY)
    clang -Ibuild/ffmpeg8/include "$src/format-offset.c" -o build/format-offset
    build/format-offset >build/FormatOffset.h
    "${objc[@]}" "${flags[@]}" "$d/src/AVAssetWriterInterleaving.m" -o build/Interleaving.o
    "${objc[@]}" "${flags[@]}" "$d/src/AVMetadataCommon.m" -o build/Metadata.o
    "${cc[@]}" -fblocks "${flags[@]}" "$src/WriterMethods.m" -o build/WriterMethods.o
    base_library "$fw/AVFoundation" "$fw/AVBase" AVFoundation
    "${ldobjc[@]}" -framework CoreMedia -framework CoreVideo -dylib -install_name "$fw/AVFoundation" \
        -current_version 2 -compatibility_version 1 build/{Interleaving,Metadata,WriterMethods}.o \
        "$root/usr/lib/native/"lib{avformat,avutil}.dylib -reexport_library "$root$fw/AVBase" \
        -reexport_framework AVFAudio -o build/AVFoundation
    install -m644 build/AVFoundation "$root$fw/AVFoundation"
    "${objc[@]}" -I"$d/include" "$src/test-writer.m" -o build/test-writer.o
    "${ldobjc[@]}" -framework CoreFoundation -framework AVFoundation -framework CoreMedia \
        build/test-writer.o -o build/test-writer
    "${objc[@]}" "$src/test-video.m" -o build/test-video.o
    "${ldobjc[@]}" -framework AVFoundation -framework CoreVideo -framework CoreMedia \
        build/test-video.o -o build/test-video
    ffmpeg -nostdin -v error -f lavfi -i "sine=frequency=375:sample_rate=48000:duration=1" \
        -ac 1 -b:a 128k -c:a aac -f adts -y build/mux-tone.aac
}

sharing() {
    local fw=$frameworks/ScreenCaptureKit.framework/Versions/A
    base_library "$fw/ScreenCaptureKit" "$fw/ScreenCaptureKitBase" ScreenCaptureKit
    "${objc[@]}" "$src/SharingPicker.m" -o build/SharingPicker.o
    "${ldobjc[@]}" -dylib -install_name "$fw/ScreenCaptureKit" -current_version 1 -compatibility_version 1 \
        -reexport_library "$root$fw/ScreenCaptureKitBase" build/SharingPicker.o -o build/ScreenCaptureKit
    install -m644 build/ScreenCaptureKit "$root$fw/ScreenCaptureKit"
    "${objc[@]}" "$src/test-sharing.m" -o build/test-sharing.o
    "${ldobjc[@]}" -framework AppKit -framework ScreenCaptureKit build/test-sharing.o -o build/test-sharing
}

indicator() {
    local fw=$frameworks/AppKit.framework/Versions/C
    base_library "$fw/AppKit" "$fw/AppKitBase" AppKit
    "${objc[@]}" "$src/InsertionIndicator.m" -o build/InsertionIndicator.o
    "${objc[@]}" "$src/ResizeCursor.m" -o build/ResizeCursor.o
    "${objc[@]}" "$src/SharingPanel.m" -o build/SharingPanel.o
    "${objc[@]}" "$src/RunningApplications.m" -o build/RunningApplications.o
    "${objc[@]}" "$src/WorkspaceOpen.m" -o build/WorkspaceOpen.o
    "${ldobjc[@]}" -dylib -install_name "$fw/AppKit" -current_version 1499.11 \
        -compatibility_version 45 -reexport_library "$root$fw/AppKitBase" \
        build/InsertionIndicator.o build/ResizeCursor.o build/SharingPanel.o build/RunningApplications.o build/WorkspaceOpen.o -framework CoreServices -framework Accessibility -o build/AppKit
    install -m644 build/AppKit "$root$fw/AppKit"
    "${objc[@]}" "$src/test-indicator.m" -o build/test-indicator.o
    "${objc[@]}" "$src/test-resize-cursor.m" -o build/test-resize-cursor.o
    "${ldobjc[@]}" -framework AppKit build/test-resize-cursor.o -o build/test-resize-cursor
    "${ldobjc[@]}" -framework AppKit build/test-indicator.o -o build/test-indicator
    "${objc[@]}" "$src/test-workspace.m" -o build/test-workspace.o
    "${ldobjc[@]}" -framework AppKit -framework UniformTypeIdentifiers build/test-workspace.o -o build/test-workspace
}

workspace_events() {
    "${objc[@]}" "$src/test-workspace-events.m" -o build/test-workspace-events.o
    "${ldobjc[@]}" -framework AppKit build/test-workspace-events.o -o build/test-workspace-events
    local mode bundle key
    for mode in Regular LSUIElement LSBackgroundOnly; do
        bundle="build/$mode.app/Contents"
        mkdir -p "$bundle/MacOS"
        cp build/test-workspace-events "$bundle/MacOS/Events"
        key=""
        if [[ $mode != Regular ]]; then key="<key>$mode</key><true/>"; fi
        cat >"$bundle/Info.plist" <<EOF
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Events</string>
<key>CFBundleIdentifier</key><string>org.example.$mode</string>
<key>CFBundlePackageType</key><string>APPL</string>
$key
</dict></plist>
EOF
    done
}

workspace_apple() {
    local bundle=build/EventTest.app/Contents
    mkdir -p "$bundle/MacOS"
    "${objc[@]}" "$src/test-workspace-apple.m" -o build/test-workspace-apple.o
    "${ldobjc[@]}" -framework AppKit -framework CoreFoundation build/test-workspace-apple.o -o build/test-workspace-apple
    cp build/test-workspace-apple "$bundle/MacOS/Events"
    sed 's/org.example.Regular/org.example.EventTest/' build/Regular.app/Contents/Info.plist >"$bundle/Info.plist"
}

geometry() {
    # Preserve the native image's export table. The pinned CoreGraphics
    # already reexports libswiftCoreGraphics, which carries the additions.
    local fw=$frameworks/CoreGraphics.framework/Versions/A
    if [[ ! -e build/CoreGraphics.original ]]; then
        [[ ! -e "$root$fw/GraphicsBase" ]] || { echo "Missing CoreGraphics backup" >&2; exit 1; }
        cp "$root$fw/CoreGraphics" build/CoreGraphics.original
    fi
    llvm-lipo -thin x86_64 build/CoreGraphics.original -output build/CoreGraphics
    install -m644 build/CoreGraphics "$root$fw/CoreGraphics"
    local channel=/usr/lib/darling/libdesktop.dylib
    "${cc[@]}" "$src/desktop/Channel.c" -o build/Channel.o
    "${ld[@]}" -dylib -install_name "$channel" -current_version 1 -compatibility_version 1 \
        build/Channel.o -o build/libdesktop.dylib
    install -m644 build/libdesktop.dylib "$root$channel"
    "${cc[@]}" "$src/desktop/Desktop.c" -o build/Desktop.o
    "${cc[@]}" "$src/desktop/test-desktop.c" -o build/test-desktop.o
    local lib=$swift/libswiftCoreGraphics.dylib base=$swift/libCGBase.dylib
    local frontend=("$src/swift-darwin" -I "$src/modules" -emit-object -parse-as-library
                    -module-name CoreGraphics "$src/CGFloat.swift")
    "${frontend[@]}" -primary-file "$src/Geometry.swift" -o build/Geometry.o
    "${frontend[@]}" "$src/Geometry.swift" -primary-file "$src/test-geometry.swift" -o build/TestGeometry.o
    "${cc[@]}" "$src/test-geometry.c" -o build/test-geometry.o
    "${cc[@]}" -fvisibility=hidden "$src/RectKeys.c" -o build/RectKeys.o
    local graphics=(-framework CoreGraphics -framework CoreFoundation -lobjc -L"$root$swift" -lswiftCore -lswiftCoreFoundation)
    base_library "$lib" "$base" swiftCoreGraphics
    "${ld[@]}" -dylib -install_name "$lib" -compatibility_version 1 -current_version 1 \
        build/Geometry.o build/RectKeys.o build/Desktop.o build/libdesktop.dylib "${graphics[@]}" -reexport_library "$root$base" -o build/libswiftCoreGraphics.dylib
    "${ld[@]}" build/test-geometry.o build/TestGeometry.o build/libswiftCoreGraphics.dylib \
        "${graphics[@]}" -o build/test-geometry
    install -m644 build/libswiftCoreGraphics.dylib "$root$lib"
    "${ld[@]}" build/test-desktop.o -framework CoreGraphics -framework CoreFoundation -o build/test-desktop
}

accessibility_client() {
    local fw=$frameworks/ApplicationServices.framework/Versions/A/Frameworks/HIServices.framework/Versions/A
    "${cc[@]}" "$src/desktop/AX.c" -o build/AX.o
    "${cc[@]}" "$src/desktop/test-ax.c" -o build/test-ax.o
    base_library "$fw/HIServices" "$fw/HIServicesBase" HIServices
    "${ld[@]}" -dylib -install_name "$fw/HIServices" -current_version 628 -compatibility_version 1 \
        -reexport_library "$root$fw/HIServicesBase" build/AX.o -framework CoreFoundation \
        build/libdesktop.dylib -o build/HIServices
    install -m644 build/HIServices "$root$fw/HIServices"
    "${objc[@]}" "$src/desktop/test-child.m" -o build/test-child.o
    "${ldobjc[@]}" build/test-child.o build/test-ax.o -framework ApplicationServices -framework CoreFoundation \
        -framework AppKit -o build/test-ax
    local app=build/TestAX.app/Contents
    mkdir -p "$app/MacOS"
    install -m644 "$src/desktop/TestAX.plist" "$app/Info.plist"
    install -m755 build/test-ax "$app/MacOS/TestAX"
}

bilinear() {
    local fw=$frameworks/MetalPerformanceShaders.framework/Versions/A
    "${objc[@]}" "$src/Bilinear.m" -o build/Bilinear.o
    "${objc[@]}" "$src/test-bilinear.m" -o build/test-bilinear.o
    base_library "$fw/MetalPerformanceShaders" "$fw/MPSBase" MetalPerformanceShaders
    "${ldobjc[@]}" -dylib -install_name "$fw/MetalPerformanceShaders" -current_version 122.5.6 \
        -compatibility_version 1 -reexport_library "$root$fw/MPSBase" build/Bilinear.o \
        -framework Metal -o build/MetalPerformanceShaders
    "${ldobjc[@]}" build/test-bilinear.o build/MetalPerformanceShaders -framework Metal -o build/test-bilinear
    install -m644 build/MetalPerformanceShaders "$root$fw/MetalPerformanceShaders"
}

frame_rate() {
    local lib=$swift/libswiftQuartzCore.dylib base=$swift/libQuartzBase.dylib
    local frontend=("$src/swift-darwin" -I "$src/rate" -emit-object -parse-as-library)
    "${frontend[@]}" -module-name QuartzCore -emit-module-path build/QuartzCore.swiftmodule \
        "$src/FrameRate.swift" -o build/FrameRate.o
    "${frontend[@]}" -I build -module-name TestRate "$src/test-rate.swift" -o build/TestRate.o
    local quartz=(-framework QuartzCore -L"$root$swift" -lswiftCore)
    base_library "$lib" "$base" swiftQuartzCore
    "${ld[@]}" -dylib -install_name "$lib" -compatibility_version 1 -current_version 1 \
        build/FrameRate.o "${quartz[@]}" -reexport_library "$root$base" -o build/libswiftQuartzCore.dylib
    "${ld[@]}" build/TestRate.o build/libswiftQuartzCore.dylib "${quartz[@]}" -o build/test-rate
    install -m644 build/libswiftQuartzCore.dylib "$root$lib"
}

locale_fixture() {
    local app=$PWD/build/test-locales.app/Contents
    mkdir -p "$app/MacOS" "$app/Resources/"{en,da}.lproj
    printf '%s\n' '"hello" = "Hello world";' >"$app/Resources/en.lproj/Localizable.strings"
    printf '%s\n' '"hello" = "Hej verden";' >"$app/Resources/da.lproj/Localizable.strings"
    printf '%s\n' '"hello" = "Åbn";' >"$app/Resources/da.lproj/Menu.strings"
    printf '%s\n' '<plist version="1.0"><dict><key>CFBundleExecutable</key><string>test-locales</string><key>CFBundleIdentifier</key><string>org.example.Locales</string><key>CFBundleDevelopmentRegion</key><string>en</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>' >"$app/Info.plist"
    "$src/swift-darwin" -I "$src/modules" -I build/locale-modules -emit-object -parse-as-library \
        -module-name CheckLocales "$src/test-locales.swift" -o build/TestLocales.o
    "${objc[@]}" "$src/test-locales.m" -o build/test-locales.o
    "${ldobjc[@]}" build/TestLocales.o build/test-locales.o -L"$root$swift" \
        -lswiftCore -lswiftFoundation -o "$app/MacOS/test-locales"
}

directory() {
    local lib=$swift/libswiftFoundation.dylib base=$swift/libURLBase.dylib
    base_library "$lib" "$base" swiftFoundation
    mkdir -p build/sort
    local frontend=("$src/swift-darwin" -I "$src/modules" -emit-object -parse-as-library)
    "${frontend[@]}" -module-name Foundation -emit-module-path build/sort/Foundation.swiftmodule \
        "$src/Comparator.swift" -o build/Comparator.o
    "${frontend[@]}" -I build/sort -module-name SortTest "$src/test-sort.swift" -o build/TestSort.o
    # Compile only our three new expression types. The declarations come
    # from the matching Foundation submodule. Its code stays in the base.
    local model=$src/../../src/external/swift-foundation/Sources/FoundationEssentials/Predicate
    local minimal=$PWD/build/essential-resources
    mkdir -p "$minimal/macosx"
    ln -sfn "$PWD/build/swift633/usr/lib/swift/shims" "$minimal/shims"
    ln -sfn "$src/../../src/external/swift/stdlib-modules/Swift.swiftmodule" "$minimal/macosx/Swift.swiftmodule"
    local predicates=("${frontend[@]}" -resource-dir "$minimal" -module-name Foundation
                      -package-name swift-foundation "$model"/{Predicate,PredicateExpression,PredicateBindings}.swift
                      "$src/Comparator.swift" "$src/StringMethods.swift")
    "${predicates[@]}" -primary-file "$src/Predicates.swift" -o build/Predicates.o
    "${predicates[@]}" "$src/Predicates.swift" -primary-file "$src/test-predicates.swift" -o build/TestPredicates.o
    local foundation=$src/../../src/external/swift/overlays/Foundation
    local foundation_args=("${frontend[@]}" -module-name Foundation -package-name swift-foundation
                           -Xcc "-fmodule-map-file=$src/foundation/module.modulemap" -import-underlying-module
                           -enable-experimental-feature BuiltinModule -enable-experimental-feature Lifetimes
                           -enable-experimental-feature AddressableTypes)
    local filepaths=("${foundation_args[@]}" "$foundation"/{URL,ReferenceConvertible,Data}.swift)
    "${filepaths[@]}" -primary-file "$src/FilePath.swift" -o build/FilePath.o
    "${filepaths[@]}" "$src/FilePath.swift" -primary-file "$src/test-file.swift" -o build/TestFile.o
    local files=("${foundation_args[@]}" "$foundation"/{DataProtocol,ContiguousBytes,Collections+DataProtocol,NSError}.swift)
    "${files[@]}" -primary-file "$src/Write.swift" -o build/Write.o
    "${files[@]}" "$src/Write.swift" -primary-file "$src/test-write.swift" -o build/TestWrite.o
    "${objc[@]}" "$src/test-pipe.m" -o build/test-pipe.o
    local transfer=("${files[@]}" "$foundation"/{URL,URLRequest,Boxing,ReferenceConvertible,Data}.swift)
    local part test
    "${transfer[@]}" -primary-file "$src/Read.swift" -o build/Read.o
    "${transfer[@]}" "$src/Read.swift" -primary-file "$src/test-read.swift" -o build/TestRead.o
    for part in Archive Session; do
        test=test-${part,,}
        "${transfer[@]}" -primary-file "$src/$part.swift" -o "build/$part.o"
        "${transfer[@]}" "$src/$part.swift" -primary-file "$src/$test.swift" -o "build/Test$part.o"
        "${objc[@]}" "$src/$test.m" -o "build/$test.o"
    done
    "${objc[@]}" "$src/SignatureCache.m" -o build/SignatureCache.o
    "${objc[@]}" "$src/Directory.m" -o build/Directory.o
    mkdir -p build/locale-modules
    local locales=("$src/swift-darwin" -I "$src/modules" -I build/locale-modules)
    "${locales[@]}" -compile-module-from-interface -module-name Foundation \
        "$src/locale/Foundation.swiftinterface" -o build/locale-modules/Foundation.swiftmodule
    "${locales[@]}" -emit-object -parse-as-library -module-name GuestLocales \
        -emit-module-path build/locale-modules/GuestLocales.swiftmodule \
        "$src/Localizations.swift" -o build/Localizations.o
    "${objc[@]}" "$src/BundleStrings.m" -o build/BundleStrings.o
    "${cc[@]}" -fvisibility=hidden "$src/IDNA.c" -o build/IDNA.o
    "$src/swift-darwin" -I "$src/modules" -emit-object -parse-as-library "$src/Encoding.swift" -o build/Encoding.o
    "${ldobjc[@]}" -dylib -install_name "$lib" -compatibility_version 300.0 \
        -current_version 1349.0 build/Archive.o build/Session.o build/Read.o build/Write.o build/FilePath.o build/Predicates.o build/Comparator.o build/Directory.o build/BundleStrings.o build/Localizations.o build/SignatureCache.o -framework CoreFoundation build/IDNA.o build/Encoding.o -licucore \
        -L"$root$swift" -lswiftCore -lswift_Concurrency -reexport_library "$root$base" -o build/libswiftFoundation.dylib
    install -m 644 build/libswiftFoundation.dylib "$root$lib"
    for part in Archive Session; do
        test=test-${part,,}
        "${ldobjc[@]}" "build/$test.o" "build/Test$part.o" -L"$root$swift" -lswiftCore \
            -lswift_Concurrency "$root$lib" -o "build/$test"
    done
    "${ldobjc[@]}" build/test-pipe.o build/TestWrite.o build/TestRead.o -L"$root$swift" -lswiftCore "$root$lib" -o build/test-pipe
    locale_fixture
    "${objc[@]}" "$src/test-signatures.m" -o build/test-signatures.o
    "${ldobjc[@]}" build/test-signatures.o "$root$lib" -o build/test-signatures
    "${objc[@]}" "$src/test-url.m" -o build/test-url.o
    "${ldobjc[@]}" build/test-url.o build/TestFile.o build/TestPredicates.o build/TestSort.o -L"$root$swift" -lswiftCore "$root$lib" -o build/test-url
}

logstore() {
    local lib=$swift/libswiftOSLog.dylib
    local logs=(-framework OSLog "$root$swift/libswiftCore.dylib" "$root$swift/libswiftFoundation.dylib")
    "${objc[@]}" "$src/LogStore.m" -o build/LogStore.o
    "${ldobjc[@]}" -dylib -install_name "$lib" -compatibility_version 1.0 \
        -current_version 1.0 build/LogStore.o "${logs[@]}" -o build/libswiftOSLog.dylib
    "${objc[@]}" "$src/test-log.m" -o build/test-log.o
    "${ldobjc[@]}" build/test-log.o build/libswiftOSLog.dylib "${logs[@]}" -o build/test-log
    install -m 644 build/libswiftOSLog.dylib "$root$lib"
}

requirements() {
    local name=LightweightCodeRequirements
    local fw=$frameworks/$name.framework
    local model=build/requirement-types
    mkdir -p "$model"
    "$src/swift-darwin" -compile-module-from-interface -module-name Foundation \
        "$src/interfaces/Foundation.swiftinterface" -o "$model/Foundation.swiftmodule"
    local signing=(-framework Foundation -framework Security -framework CoreFoundation -lobjc -L"$root$swift" -lswiftCore -lswiftFoundation)
    local frontend=("$src/swift-darwin" -I "$model" -I "$src/modules" -emit-object -parse-as-library)
    "${frontend[@]}" -module-name "$name" -emit-module-path "build/$name.swiftmodule" \
        "$src/Requirements.swift" "$src/Launch.swift" -o build/Requirements.o
    python3 -I "$src/task-source.py" >build/DarlingTask.inc
    "${cc[@]}" -fblocks -fobjc-exceptions -nostdlibinc -Ibuild -Wno-unused-variable \
        -fvisibility=hidden "$src/LaunchTask.m" -o build/LaunchTask.o
    "${cc[@]}" -fvisibility=hidden "$src/Signing.c" -o build/Signing.o
    "${ld[@]}" -dylib -install_name "$fw/Versions/A/$name" -compatibility_version 1.0 \
        -current_version 1.0 build/Requirements.o build/Signing.o build/LaunchTask.o "${signing[@]}" -o "build/$name"
    "${frontend[@]}" -I build -module-name SigningTest "$src/test-requirements.swift" -o build/TestSigning.o
    "${cc[@]}" "$src/test-signing.c" -o build/test-signing.o
    "${ld[@]}" build/test-signing.o build/TestSigning.o "build/$name" "${signing[@]}" -o build/test-signing
    "${frontend[@]}" -I build -module-name LaunchTest "$src/test-launch.swift" -o build/TestLaunch.o
    "${objc[@]}" "$src/test-launch.m" -o build/test-launch.o
    "${ld[@]}" build/test-launch.o build/TestLaunch.o "build/$name" "${signing[@]}" -o build/test-launch
    install -Dm644 "build/$name" "$root$fw/Versions/A/$name"
    ln -sfn A "$root$fw/Versions/Current"
    ln -sfn "Versions/Current/$name" "$root$fw/$name"
}

network() {
    local n=$src/network lib=/usr/lib/libnetwork.dylib base=/usr/lib/libNetBase.dylib
    local slib=$swift/libswiftNetwork.dylib sbase=$swift/libNetSwiftBase.dylib
    local deps=(-L"$root$swift" -lswiftCore -lswiftDarwin -lnetwork)
    local overlay=$src/../../src/external/swift/overlays
    { echo 'import GuestNetwork'; cat "$overlay"/Network/NWProtocol.swift; } >build/NWProtocol.swift
    mkdir -p build/net-modules
    "$src/swift-darwin" -module-name Darwin -emit-module -parse-as-library "$overlay"/Darwin/POSIXError.swift -o build/net-modules/Darwin.swiftmodule
    local frontend=("$src/swift-darwin" -I "$n" -I build/net-modules -parse-as-library -module-name Network)
    "${frontend[@]}" -emit-ir -enable-testing build/NWProtocol.swift -o build/base.ll
    "${frontend[@]}" -emit-ir build/NWProtocol.swift "$n/Types.swift" -primary-file "$n/Framer.swift" -o build/framer.ll
    "${frontend[@]}" -emit-module build/NWProtocol.swift "$n/Types.swift" "$n/Framer.swift" -o build/Network.swiftmodule
    python3 "$n/constructors.py"
    "${cc[@]}" -Wno-override-module -O2 build/linked-framer.ll -o build/Framer.o
    "${objc[@]}" "$n/Transport.m" -o build/Transport.o
    base_library "$lib" "$base" network
    "${ldobjc[@]}" -dylib -install_name "$lib" -compatibility_version 1.0 -current_version 1.0 \
        build/Transport.o -reexport_library "$root$base" -o build/libnetwork.dylib
    install -m 644 build/libnetwork.dylib "$root$lib"
    base_library "$slib" "$sbase" swiftNetwork
    "${ldobjc[@]}" -dylib -install_name "$slib" -compatibility_version 1.0 -current_version 1.0 \
        build/Framer.o "${deps[@]}" -reexport_library "$root$sbase" -o build/libswiftNetwork.dylib
    install -m 644 build/libswiftNetwork.dylib "$root$slib"
    local frontend=("$src/swift-darwin" -I "$n" -I build/net-modules -I build -parse-as-library)
    "${frontend[@]}" -emit-object -module-name GuestTest "$n/test-framer.swift" -o build/TestFramer.o
    "${frontend[@]}" -emit-object -module-name Network build/NWProtocol.swift "$n/test-params.swift" \
        -primary-file "$n/test-stack.swift" -o build/TestStack.o
    "${objc[@]}" "$n/test-framer.m" -o build/test-framer.o
    "${ldobjc[@]}" build/test-framer.o build/TestFramer.o build/TestStack.o "${deps[@]}" -lswiftNetwork -o build/test-framer
}

observers() {
    local lib=/usr/lib/libOpenAttributeGraph.dylib base=/usr/lib/libOpenAttributeGraphBase.dylib
    "$src/swift-darwin" -I "$src/ui" -emit-object -parse-as-library -module-name GraphObservers \
        "$src/ui/Observers.swift" -o build/Observers.o
    base_library "$lib" "$base" OpenAttributeGraph
    "${ldobjc[@]}" -dylib -install_name "$lib" -compatibility_version 1.0 \
        build/Observers.o -L"$root$swift" -lswiftCore -reexport_library "$root$base" -o build/libOpenAttributeGraph.dylib
    install -m 644 build/libOpenAttributeGraph.dylib "$root$lib"
}

swiftui() {
    local u=$src/ui
    local model=build/ui-modules
    mkdir -p "$model"
    local frontend=("$src/swift-darwin" -I "$model" -I "$u" -I "$src/modules" -package-name GuestUI)
    for name in Foundation CoreGraphics Observation OpenAttributeGraph SwiftUI; do
        "${frontend[@]}" -compile-module-from-interface -module-name "$name" \
            "$u/$name.swiftinterface" -o "$model/$name.swiftmodule"
    done
    "${frontend[@]}" -emit-object -parse-as-library -module-name UIAdditions -module-abi-name SwiftUI \
        -emit-module-path "$model/UIAdditions.swiftmodule" "$u/Storage.swift" "$u/Grid.swift" "$u/Split.swift" "$u/Scroll.swift" "$u/Editor.swift" "$u/Gradient.swift" "$u/Menu.swift" "$u/ButtonSizing.swift" "$u/Buttons.swift" "$u/Accessibility.swift" "$u/Anchors.swift" "$u/Unavailable.swift" "$u/Forms.swift" "$u/List.swift" "$u/Toolbar.swift" "$u/Toggle.swift" "$u/Tasks.swift" "$u/Picker.swift" "$u/Keyframes.swift" "$u/Animator.swift" "$u/Pointer.swift" "$u/Renderer.swift" "$u/Effects.swift" "$u/Material.swift" "$u/Presentation.swift" "$u/Image.swift" "$u/Shaders.swift" "$u/Commands.swift" "$u/LabeledContent.swift" "$u/Canvas.swift" -o build/Storage.o
    local fw=$frameworks/SwiftUI.framework/Versions/A
    local deps=(-L"$root$swift" -lswiftCore -lswiftFoundation -lswiftCoreGraphics -lswiftCoreFoundation -lswift_Concurrency -lswiftObservation -framework Metal -lOpenAttributeGraph -framework CoreText -framework CoreGraphics -framework QuartzCore -framework AppKit -framework CoreFoundation)
    "${frontend[@]}" -emit-object -parse-as-library -module-name CheckUI "$u/test-storage.swift" -o build/TestStorage.o
    "${objc[@]}" "$u/test-storage.m" -o build/test-storage.o
    "${objc[@]}" "$u/Rows.m" -o build/Rows.o
    "${objc[@]}" "$u/Editor.m" -o build/Editor.o
    "${objc[@]}" "$u/Menus.m" -o build/Menus.o
    "${objc[@]}" "$u/Lifecycle.m" -o build/Lifecycle.o
    "${objc[@]}" "$u/Playback.m" -o build/Playback.o
    "${objc[@]}" "$u/Hover.m" -o build/Hover.o
    "${objc[@]}" "$u/Drawing.m" -o build/Drawing.o
    "${objc[@]}" "$u/Canvas.m" -o build/Canvas.o
    "${objc[@]}" "$u/Accessibility.m" -o build/Accessibility.o
    "${objc[@]}" "$u/Toolbar.m" -o build/Toolbar.o
    "${objc[@]}" "$u/Toggle.m" -o build/Toggle.o
    "${cc[@]}" "$u/ModifierTables.c" -o build/ModifierTables.o
    "${objc[@]}" "$u/Presentation.m" -o build/Presentation.o
    python3 -I "$u/symbols.py" >build/Symbols.inc
    "${objc[@]}" -Ibuild "$u/Image.m" -o build/Image.o
    "${objc[@]}" "$u/Shaders.m" -o build/Shaders.o
    "${objc[@]}" "$u/Commands.m" -o build/Commands.o
    "${objc[@]}" "$src/test-metal.m" -o build/test-metal.o
    "${ldobjc[@]}" build/test-metal.o -framework Metal -o build/test-metal
    base_library "$fw/SwiftUI" "$fw/SwiftUIBase" SwiftUI
    # Link the parent in its own image so super.init resolves to the
    # original OpenSwiftUI class even when the overlay exports the same ABI.
    "${frontend[@]}" -emit-object -parse-as-library -module-name HostingBridge \
        -emit-module-path "$model/HostingBridge.swiftmodule" "$u/HostingBase.swift" -o build/HostingBase.o
    "${ldobjc[@]}" -dylib -install_name "$fw/HostingBridge" build/HostingBase.o \
        "${deps[@]}" "$root$fw/SwiftUIBase" -o build/HostingBridge
    "${frontend[@]}" -emit-object -parse-as-library -module-name HostingAdditions -module-abi-name SwiftUI \
        "$u/Hosting.swift" -o build/Hosting.o
    "${objc[@]}" "$u/Hosting.m" -o build/ArchiveView.o
    # Export the new descriptor and its initializer slots. Keep the
    # OpenSwiftUI metadata accessor for the original superclass dispatch.
    local -a hosting=()
    local symbol
    for symbol in Mn '04rootE0ACyxGx_tcfCTq' '5coder04rootE0ACyxGSgSo7NSCoderC_xtcf'{C,CTj,CTq,c}; do
        hosting+=(-alias '_$s7SwiftUI18ArchiveHostingViewC'"$symbol" '_$s7SwiftUI13NSHostingViewC'"${symbol/rootE0/rootD0}")
    done
    "${ldobjc[@]}" -dylib -install_name "$fw/SwiftUI" -compatibility_version 1.0 -current_version 1.0 \
        -alias '_$s7SwiftUI17EnvironmentValuesVAAE7dismissAA13DismissActionVvpMV' '_$s7SwiftUI17EnvironmentValuesV7dismissAA13DismissActionVvpMV' \
        -alias '_$s7SwiftUI17EnvironmentValuesVAAE10openWindowAA04OpenF6ActionVvpMV' '_$s7SwiftUI17EnvironmentValuesV10openWindowAA04OpenF6ActionVvpMV' \
        -alias '_$s7SwiftUI17EnvironmentValuesVAAE18_buttonBorderShapeAA06ButtonfG0VvpMV' '_$s7SwiftUI17EnvironmentValuesV18_buttonBorderShapeAA06ButtonfG0VvpMV' \
        "${hosting[@]}" build/Hosting.o build/ArchiveView.o build/HostingBridge build/Storage.o build/Rows.o build/Editor.o build/Menus.o build/Lifecycle.o build/Playback.o build/Hover.o build/Drawing.o build/Canvas.o build/Accessibility.o build/Toolbar.o build/Toggle.o build/ModifierTables.o build/Presentation.o build/Image.o build/Shaders.o build/Commands.o "${deps[@]}" -reexport_library "$root$fw/SwiftUIBase" -o build/SwiftUI
    "${ldobjc[@]}" build/test-storage.o build/TestStorage.o build/SwiftUI "${deps[@]}" -o build/test-storage
    "${objc[@]}" "$u/test-scroll.m" -o build/TestWheel.o
    # Compile a consumer that sees both designated initializers.
    sed 's/public init(rootView: Content)/public required init(rootView: Content)\n    public required init?(coder: NSCoder, rootView: Content)/' \
        "$u/SwiftUI.swiftinterface" > build/SwiftUI.swiftinterface
    echo 'import GuestHosting' >> build/SwiftUI.swiftinterface
    "${frontend[@]}" -compile-module-from-interface -module-name SwiftUI \
        build/SwiftUI.swiftinterface -o "$model/SwiftUI.swiftmodule"
    local test
    local -a extras
    for test in grid gradient keyframes playback pointer renderer canvas effects presentation image hosting shader split scroll editor menu lifecycle buttons accessibility forms list toolbar toggle tasks picker unavailable anchors focus popover selection material groups glass layer commands defaults backdrop activation; do
        "${frontend[@]}" -emit-object -parse-as-library -module-name "Check${test^}" \
            "$u/test-$test.swift" -o "build/Test${test^}.o"
        extras=()
        if [[ $test == tasks ]]; then
            "${cc[@]}" "$u/test-tasks.c" -o build/TaskCounters.o
            extras+=(build/TaskCounters.o)
        fi
        if [[ $test == lifecycle ]]; then
            "${objc[@]}" "$u/test-lifecycle.m" -o build/test-lifecycle.o
            extras+=(build/test-lifecycle.o)
        fi
        if [[ $test == scroll ]]; then extras+=(build/TestWheel.o); fi
        "${ldobjc[@]}" "build/Test${test^}.o" "${extras[@]}" build/SwiftUI "${deps[@]}" -o "build/test-$test"
    done
    python3 -I "$u/select-conformances.py"
    install -m 644 build/HostingBridge "$root$fw/HostingBridge"
    install -m 644 build/SwiftUIBase-selected "$root$fw/SwiftUIBase"
    install -m 644 build/SwiftUI "$root$fw/SwiftUI"
}

pixel() {
    local fw=$frameworks/CoreVideo.framework/Versions/A
    "${cc[@]}" -DDARLING_STANDALONE_OVERLAY -I"$src" \
        "$src/../../src/frameworks/CoreVideo/src/CVFormatDescription.c" -o build/Pixel.o
    "${cc[@]}" "$src/test-pixel.c" -o build/test-pixel.o
    base_library "$fw/CoreVideo" "$fw/CoreVideoBase" CoreVideo
    "${ld[@]}" -dylib -install_name "$fw/CoreVideo" -compatibility_version 1.2 -current_version 1.5 \
        build/Pixel.o -framework CoreFoundation -reexport_library "$root$fw/CoreVideoBase" -o build/CoreVideo
    install -m644 build/CoreVideo "$root$fw/CoreVideo"
    "${ld[@]}" build/test-pixel.o -framework CoreVideo -framework CoreFoundation -o build/test-pixel
}

video_properties() {
    local fw=$frameworks/VideoToolbox.framework/Versions/A
    local v=$src/../../src/frameworks/VideoToolbox/src
    local name
    for name in VTCompressionSession VTSessions VTEncoderKeys; do
        "${cc[@]}" -DDARLING_STANDALONE_OVERLAY -I"$src" "$v/$name.c" -o "build/$name.o"
    done
    base_library "$fw/VideoToolbox" "$fw/VideoToolboxBase" VideoToolbox
    "${ld[@]}" -dylib -install_name "$fw/VideoToolbox" -compatibility_version 1.0 \
        -current_version 1.0 build/VTCompressionSession.o build/VTSessions.o build/VTEncoderKeys.o -framework CoreFoundation \
        -reexport_library "$root$fw/VideoToolboxBase" -o build/VideoToolbox
    install -m 644 build/VideoToolbox "$root$fw/VideoToolbox"
    "${cc[@]}" "$src/test-vtrate.c" -o build/test-vtrate.o
    "${ld[@]}" build/test-vtrate.o -framework VideoToolbox -framework CoreFoundation -o build/test-vtrate
}

asset_export() {
    local lib=$swift/libswiftAVFoundation.dylib base=$swift/libAVFoundationBase.dylib
    local d=$src/../../src/frameworks/AVFoundation
    local frontend=("$src/swift-darwin" -I build/ui-modules -I "$src/ui" -I "$src/modules" -emit-object -parse-as-library)
    local deps=(-framework AVFoundation -framework CoreMedia -L"$root$swift" -lswiftCore -lswiftFoundation -lswift_Concurrency)
    "${objc[@]}" "$src/Export.m" -o build/Export.o
    "${cc[@]}" -DDARLING_STANDALONE_OVERLAY -I"$src" -Ibuild "$d/src/AVAssetExportMux.c" -o build/ExportMux.o
    "${frontend[@]}" -module-name AVFoundation -emit-module-path build/AVFoundation.swiftmodule "$src/Asset.swift" -o build/Asset.o
    "${frontend[@]}" -I build -module-name GuestAssetTest "$src/test-asset.swift" -o build/TestAsset.o
    base_library "$lib" "$base" swiftAVFoundation
    "${ldobjc[@]}" -dylib -install_name "$lib" -compatibility_version 1.0 -current_version 1.0 \
        build/{Asset,Export,ExportMux}.o "${deps[@]}" "$root/usr/lib/native/"lib{avformat,avcodec,avutil}.dylib \
        -reexport_library "$root$base" -o build/libswiftAVFoundation.dylib
    install -m 644 build/libswiftAVFoundation.dylib "$root$lib"
    "${ldobjc[@]}" build/TestAsset.o "${deps[@]}" build/libswiftAVFoundation.dylib -o build/test-asset
}

hardware() {
    local lib=$swift/libswiftCoreAudio.dylib base=$swift/libCoreAudioBase.dylib
    local frontend=("$src/swift-darwin" -I "$src/audio" -emit-object -parse-as-library)
    local deps=(-framework CoreAudio -L"$root$swift" -lswiftCore)
    "${objc[@]}" "$src/audio/Hardware.m" -o build/HardwareBridge.o
    "${frontend[@]}" -module-name CoreAudio -emit-module-path build/CoreAudio.swiftmodule \
        "$src/audio/Hardware.swift" -o build/Hardware.o
    "${frontend[@]}" -I build -module-name GuestHardwareTest "$src/audio/test-hardware.swift" -o build/TestHardware.o
    base_library "$lib" "$base" swiftCoreAudio
    "${ldobjc[@]}" -dylib -install_name "$lib" -compatibility_version 1.0 -current_version 1.0 \
        build/Hardware.o build/HardwareBridge.o "${deps[@]}" -reexport_library "$root$base" -o build/libswiftCoreAudio.dylib
    install -m 644 build/libswiftCoreAudio.dylib "$root$lib"
    "${ldobjc[@]}" build/TestHardware.o "${deps[@]}" build/libswiftCoreAudio.dylib -o build/test-hardware
}

# The Wayland backend is a Cocotron submodule. Apply the same source change
# to a build copy, keeping the submodule and its gitlink clean.
wayland_resize() {
    local backend=$frameworks/AppKit.framework/Versions/C/Resources/Backends/Wayland.backend/Contents/MacOS
    local source="$src/../../src/external/cocotron/AppKit/Wayland.backend/WaylandWindow.m"
    local original=build/Wayland.original
    [[ -e $original ]] || original="$root$backend/Wayland"
    # This category shares the nightly's internal WaylandWindow ABI.
    echo "492e6273479eae7118d05f646787665da39b9ff106807973c5cadcebd3864ff6  $original" | sha256sum --check -
    local method='/^- (void) configureReportDeferred: (NSNumber \*) flags {/,/^}/p'
    sed -n "$method" "$source" | sha256sum | grep -qx '79ec328ddff6edb6da68ba7af8d1865f06d0bd2905bc14488231fd02266da933  -' ||
        { echo 'Review changed Cocotron configure handler before building the Wayland overlay.' >&2; exit 1; }
    local shortcuts='/^- (void) updateShortcutsInhibitor {/,/^}/p'
    sed -n "$shortcuts" "$source" | sha256sum | grep -qx 'e22173990b1c943b188cd6f8e92522de9702e29edc578eac4f12b3c6d5ed320c  -' ||
        { echo 'Review changed Cocotron shortcut handling before building the Wayland overlay.' >&2; exit 1; }
    local focus='/^- (BOOL) mapWouldTakeFocusFromOthers {/,/^}/p'
    sed -n "$focus" "$source" | sha256sum | grep -qx 'a44da38bd01a1b76b33f8062d905c51ab1d44d722521cd70ff3143c71a0f3cc2  -' ||
        { echo 'Review changed Cocotron focus handling before building the Wayland overlay.' >&2; exit 1; }
    patch --batch --fuzz=0 -o build/WaylandFocus.m "$source" < "$src/desktop/wayland-reopen.patch"
    local activation='/^- (void) reportActivationDisplayingIfNeeded: (BOOL) displayIfNeeded {/,/^}/p'
    sed -n "$activation" "$source" | sha256sum | grep -qx '6dade91b27e7a1f34aa560635281b9e5af271a123c7ebbdaade191c21f622afc  -' ||
        { echo 'Review changed Cocotron activation handler before building the Wayland overlay.' >&2; exit 1; }
    local display="${source%/*}/WaylandDisplay.m"
    local menu='/^- (void) _mainMenuDidChange: (NSMenu \*) menu {/,/^}/p'
    sed -n "$menu" "$display" | sha256sum | grep -qx '6da68a07afa93ec875434b040a7a7818e862d8393f0860be868d583c7cecd808  -' ||
        { echo 'Review changed Cocotron menu handler before building the Wayland overlay.' >&2; exit 1; }
    patch --batch --fuzz=0 -o build/WaylandDisplay.m "$display" < "$src/desktop/wayland-menu.patch"
    patch --batch --fuzz=0 -o build/WaylandShortcuts.m "$source" < "$src/desktop/wayland-shortcuts.patch"
    patch --batch --fuzz=0 -o build/WaylandActivation.m "$source" < "$src/desktop/wayland-motion.patch"
    if grep -q 'orderSubWindows:' "$source"; then
        echo 'Review upstream Wayland subwindow ordering before applying this overlay.' >&2
        exit 1
    fi
    patch --batch --fuzz=0 -o build/WaylandOrder.m "$source" < "$src/desktop/wayland-order.patch"
    patch --batch --fuzz=0 -o build/WaylandWindow.m "$source" < "$src/desktop/wayland-resize.patch"
    {
        sed -n '1,/\*\//p' "$source"
        echo '#import "WaylandABI.h"'
        echo '@implementation WaylandWindow (ResizeDisplay)'
        sed -n "$method" build/WaylandWindow.m
        sed -n '/^- (void) orderSubWindows: (NSArray \*) subwindows {/,/^}/p' build/WaylandOrder.m
        sed -n "$focus" build/WaylandFocus.m
        sed -n "$activation" build/WaylandActivation.m
        sed -n "$shortcuts" build/WaylandShortcuts.m
        echo '@end'
        sed -n '1,/\*\//p' "$display"
        echo '@implementation WaylandDisplay (WindowMenu)'
        sed -n "$menu" build/WaylandDisplay.m
        echo '@end'
    } >build/ResizeDisplay.m
    "${cc[@]}" -I"$src" -I"$src/desktop" build/ResizeDisplay.m -o build/ResizeDisplay.o
    base_library "$backend/Wayland" "$backend/WLBase" Wayland
    "${ldobjc[@]}" -dylib -install_name "$backend/Wayland" -reexport_library "$root$backend/WLBase" \
        -framework AppKit -framework CoreGraphics -framework CoreFoundation build/ResizeDisplay.o -o build/Wayland
    llvm-lipo build/Wayland.original -replace x86_64 build/Wayland -output build/Wayland.fat
    install -m 755 build/Wayland.fat "$root$backend/Wayland"
}

if [[ ${1:-} == --wayland-resize ]]; then
    wayland_resize
    exit 0
fi

midi
services
keys
intents
content
sink
directory
hardware
pixel
sample
video_properties
writer
indicator
workspace_events
workspace_apple
sharing
geometry
accessibility_client
bilinear
frame_rate
logstore
requirements
network
observers
swiftui
asset_export
