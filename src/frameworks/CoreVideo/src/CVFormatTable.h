/*
 This file is part of Darling.

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.
*/

#pragma once

// The layout of the pixel formats that can be created: planes, and for each the bytes per
// element (a pixel, or for a chroma plane a Cb/Cr pair) and the subsampling.
struct __CVFormat {
	OSType type;
	size_t planeCount; // 0 for a single plane that does not make the buffer planar
	size_t bytesPerElement[kMaxPlanes];
	size_t horizontalSubsampling[kMaxPlanes];
	size_t verticalSubsampling[kMaxPlanes];
};

static const struct __CVFormat formats[] = {
	{ 0x00000020, 0, { 4 }, { 1 }, { 1 } }, // kCVPixelFormatType_32ARGB
	{ 'BGRA', 0, { 4 }, { 1 }, { 1 } },
	{ 'RGBA', 0, { 4 }, { 1 }, { 1 } },
	{ 'ABGR', 0, { 4 }, { 1 }, { 1 } },
	{ 0x00000018, 0, { 3 }, { 1 }, { 1 } }, // kCVPixelFormatType_24RGB
	{ '24BG', 0, { 3 }, { 1 }, { 1 } },
	{ 'L008', 0, { 1 }, { 1 }, { 1 } },
	{ 0x00000008, 0, { 1 }, { 1 }, { 1 } }, // kCVPixelFormatType_8Indexed
	{ 'RGhA', 0, { 8 }, { 1 }, { 1 } },
	{ '2vuy', 0, { 2 }, { 1 }, { 1 } },
	{ 'yuvs', 0, { 2 }, { 1 }, { 1 } },
	{ '420v', 2, { 1, 2 }, { 1, 2 }, { 1, 2 } },
	{ '420f', 2, { 1, 2 }, { 1, 2 }, { 1, 2 } },
	{ '422v', 2, { 1, 2 }, { 1, 2 }, { 1, 1 } },
	{ '422f', 2, { 1, 2 }, { 1, 2 }, { 1, 1 } },
	{ 'y420', 3, { 1, 1, 1 }, { 1, 2, 2 }, { 1, 2, 2 } },
};

static const struct __CVFormat* formatForType(OSType type)
{
	for (size_t i = 0; i < sizeof(formats) / sizeof(formats[0]); i++) {
		if (formats[i].type == type)
			return &formats[i];
	}
	return NULL;
}
