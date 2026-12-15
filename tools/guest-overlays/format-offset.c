// SPDX-License-Identifier: GPL-3.0-or-later
// Generate from the same x86-64 headers used by the host FFmpeg bridge.
// A Linux header cannot be included directly by the macOS cross compiler.
#include <stddef.h>
#include <stdio.h>
#include <libavformat/avformat.h>

#if LIBAVFORMAT_VERSION_MAJOR != 62 || !defined(__x86_64__)
#error The standalone build needs the FFmpeg 8 headers for x86-64
#endif

int main(void) {
    printf("#define AVAW_METADATA_OFFSET %zu\n", offsetof(AVFormatContext, metadata));
    return 0;
}
