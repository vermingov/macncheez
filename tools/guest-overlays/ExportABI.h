// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "FormatOffset.h"
#define FIELD(object, type, field, result) (*(result *)((char *)(object) + OFFSET_##type##_##field))
typedef struct AVFormatContext AVFormatContext;
typedef struct AVIOContext AVIOContext;
typedef struct AVStream AVStream;
typedef struct AVCodecParameters AVCodecParameters;
typedef struct AVPacket AVPacket;
typedef struct AVDictionary AVDictionary;
typedef struct { int num, den; } AVRational;
typedef long long int64_t;
typedef long ssize_t;
typedef unsigned long size_t;
typedef unsigned char uint8_t;
enum { O_RDONLY = 0, O_WRONLY = 1, O_CREAT = 0x200, O_EXCL = 0x800, O_CLOEXEC = 0x1000000,
       SEEK_SET = 0, SEEK_CUR = 1, SEEK_END = 2, EINTR = 4, EIO = 5, EINVAL = 22,
       AVSEEK_SIZE = 0x10000, AVSEEK_FORCE = 0x20000, AVERROR_EOF = -541478725 };
extern int *__error(void);
#define errno (*__error())
#define AVERROR(e) (-(e))
#define NULL ((void *)0)
extern int open(const char *, int, ...), close(int), unlink(const char *);
extern int64_t lseek(int, int64_t, int);
extern ssize_t read(int, void *, size_t), write(int, const void *, size_t);
extern void *av_malloc(size_t);
extern void av_free(void *), av_freep(void *);
extern AVIOContext *avio_alloc_context(uint8_t *, int, int, void *, int (*)(void *, uint8_t *, int),
                                      int (*)(void *, const uint8_t *, int), int64_t (*)(void *, int64_t, int));
extern void avio_context_free(AVIOContext **), avio_flush(AVIOContext *);
extern AVFormatContext *avformat_alloc_context(void);
extern int avformat_open_input(AVFormatContext **, const char *, const void *, AVDictionary **);
extern int avformat_find_stream_info(AVFormatContext *, AVDictionary **);
extern int avformat_alloc_output_context2(AVFormatContext **, const void *, const char *, const char *);
extern AVStream *avformat_new_stream(AVFormatContext *, const void *);
extern int avcodec_parameters_copy(AVCodecParameters *, const AVCodecParameters *);
extern int av_dict_copy(AVDictionary **, const AVDictionary *, int);
extern int avformat_write_header(AVFormatContext *, AVDictionary **);
extern AVPacket *av_packet_alloc(void);
extern void av_packet_free(AVPacket **);
extern void av_packet_rescale_ts(AVPacket *, AVRational, AVRational);
extern int av_read_frame(AVFormatContext *, AVPacket *);
extern int av_interleaved_write_frame(AVFormatContext *, AVPacket *), av_write_trailer(AVFormatContext *);
extern void avformat_close_input(AVFormatContext **), avformat_free_context(AVFormatContext *);
