project(QuickLookUI)

set(FRAMEWORK_VERSION "A")

remove_sdk_framework(QuickLookUI)

# GUESS: not documented; copied from Quartz. dyld refuses a client that records a higher
# minimum compatibility version than this.
set(DYLIB_COMPAT_VERSION "1.0.0")
set(DYLIB_CURRENT_VERSION "1.0.0")

generate_sdk_framework(QuickLookUI
	VERSION ${FRAMEWORK_VERSION}
	HEADER "include/QuickLookUI"
)

include_directories(
	${CMAKE_CURRENT_SOURCE_DIR}/include
)

add_framework(QuickLookUI
	FAT
	CURRENT_VERSION
	VERSION ${FRAMEWORK_VERSION}

	SOURCES
		src/QLPreviewItem.m
		src/QLPreviewMenuItem.m
		src/QLPreviewPanel.m
		src/QLPreviewView.m
		src/QLSeamlessDocumentOpener.m

	DEPENDENCIES
		system
		objc
		Foundation
		AppKit
)

# WebCore looks under the Quartz umbrella. Resolve that path and the public
# install name to the same image so there is only one set of Objective-C classes.
InstallSymlink("../../../../QuickLookUI.framework"
    "${CMAKE_INSTALL_PREFIX}/libexec/darling/System/Library/Frameworks/Quartz.framework/Versions/A/Frameworks/QuickLookUI.framework")
