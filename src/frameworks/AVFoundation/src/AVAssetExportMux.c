// SPDX-License-Identifier: GPL-3.0-or-later
// Remux through guest descriptors so that paths are resolved by Darling.
#ifdef DARLING_STANDALONE_OVERLAY
#include "ExportABI.h"
#else
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <libavformat/avformat.h>
#define FIELD(object, type, field, result) ((object)->field)
#endif

extern int darling_avformat_available(void), darling_avcodec_available(void), darling_avutil_available(void);
typedef _Bool (*CancelCheck)(void *);

static int read_input(void *opaque, uint8_t *buffer, int count) {
    ssize_t n;
    do { n = read(*(int *)opaque, buffer, count); } while (n < 0 && errno == EINTR);
    return n < 0 ? AVERROR(errno) : n == 0 ? AVERROR_EOF : (int)n;
}
#if defined(LIBAVFORMAT_VERSION_MAJOR) && LIBAVFORMAT_VERSION_MAJOR < 61
static int write_output(void *opaque, uint8_t *buffer, int count)
#else
static int write_output(void *opaque, const uint8_t *buffer, int count)
#endif
{
    int done = 0;
    while (done < count) {
        ssize_t n = write(*(int *)opaque, buffer + done, count - done);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return AVERROR(n < 0 ? errno : EIO);
        done += (int)n;
    }
    return done;
}
static int64_t seek_file(void *opaque, int64_t offset, int mode) {
    int fd = *(int *)opaque;
    mode &= ~AVSEEK_FORCE;
    if (mode == AVSEEK_SIZE) {
        int64_t current = lseek(fd, 0, SEEK_CUR);
        if (current < 0) return AVERROR(errno);
        int64_t size = lseek(fd, 0, SEEK_END);
        if (lseek(fd, current, SEEK_SET) < 0) return AVERROR(errno);
        return size;
    }
    if (mode != SEEK_SET && mode != SEEK_CUR && mode != SEEK_END) return AVERROR(EINVAL);
    int64_t pos = lseek(fd, offset, mode);
    return pos < 0 ? AVERROR(errno) : pos;
}
static AVIOContext *file_io(int *fd, int output) {
    uint8_t *data = av_malloc(65536);
    if (!data) return NULL;
    AVIOContext *io = avio_alloc_context(data, 65536, output, fd, output ? NULL : read_input,
                                         output ? write_output : NULL, seek_file);
    if (!io) av_free(data);
    return io;
}
static void release_io(AVIOContext **io) {
    if (*io) {
        av_freep(&FIELD(*io, AVIOContext, buffer, uint8_t *));
        avio_context_free(io);
    }
}
#define STREAM(ctx, i) FIELD(ctx, AVFormatContext, streams, AVStream **)[i]
#define PARAMETERS(stream) FIELD(stream, AVStream, codecpar, AVCodecParameters *)
#define TIMEBASE(stream) FIELD(stream, AVStream, time_base, AVRational)

int AVExportPassthroughMP4(const char *source, const char *destination, CancelCheck cancelled, void *token) {
    if (!source || !destination || !darling_avformat_available() || !darling_avcodec_available() ||
        !darling_avutil_available()) return -1;
    int input = open(source, O_RDONLY | O_CLOEXEC), output = -1;
    if (input < 0) return -1;
    int status = -1;
    AVFormatContext *src = avformat_alloc_context(), *dst = NULL;
    AVIOContext *reader = file_io(&input, 0), *writer = NULL;
    AVPacket *packet = av_packet_alloc();
    if (!src || !reader || !packet || cancelled(token)) goto cleanup;
    FIELD(src, AVFormatContext, pb, AVIOContext *) = reader;
    if (avformat_open_input(&src, NULL, NULL, NULL) < 0 || avformat_find_stream_info(src, NULL) < 0)
        goto cleanup;
    unsigned streams = FIELD(src, AVFormatContext, nb_streams, unsigned);
    if (!streams || avformat_alloc_output_context2(&dst, NULL, "mp4", NULL) < 0) goto cleanup;
    if (av_dict_copy(&FIELD(dst, AVFormatContext, metadata, AVDictionary *),
                     FIELD(src, AVFormatContext, metadata, AVDictionary *), 0) < 0) goto cleanup;
    for (unsigned i = 0; i < streams; ++i) {
        AVStream *in = STREAM(src, i);
        AVStream *out = avformat_new_stream(dst, NULL);
        if (!out || avcodec_parameters_copy(PARAMETERS(out), PARAMETERS(in)) < 0) goto cleanup;
        FIELD(PARAMETERS(out), AVCodecParameters, codec_tag, unsigned) = 0;
        TIMEBASE(out) = TIMEBASE(in);
        FIELD(out, AVStream, avg_frame_rate, AVRational) = FIELD(in, AVStream, avg_frame_rate, AVRational);
        if (av_dict_copy(&FIELD(out, AVStream, metadata, AVDictionary *),
                         FIELD(in, AVStream, metadata, AVDictionary *), 0) < 0) goto cleanup;
    }
    if (cancelled(token)) goto cleanup;
    output = open(destination, O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC, 0600);
    if (output < 0 || !(writer = file_io(&output, 1))) goto cleanup;
    FIELD(dst, AVFormatContext, pb, AVIOContext *) = writer;
    if (avformat_write_header(dst, NULL) < 0) goto cleanup;
    while (!cancelled(token)) {
        int rc = av_read_frame(src, packet);
        if (rc == AVERROR_EOF) {
            if (av_write_trailer(dst) < 0) goto cleanup;
            avio_flush(writer);
            if (!FIELD(writer, AVIOContext, error, int) && !cancelled(token)) status = 0;
            break;
        }
        if (rc < 0) goto cleanup;
        unsigned index = FIELD(packet, AVPacket, stream_index, int);
        if (index >= streams) goto cleanup;
        av_packet_rescale_ts(packet, TIMEBASE(STREAM(src, index)), TIMEBASE(STREAM(dst, index)));
        FIELD(packet, AVPacket, pos, int64_t) = -1;
        if (av_interleaved_write_frame(dst, packet) < 0) goto cleanup;
    }
cleanup:
    av_packet_free(&packet);
    avformat_close_input(&src);
    avformat_free_context(dst);
    release_io(&reader);
    release_io(&writer);
    close(input);
    if (output >= 0) {
        if (close(output)) status = -1;
        if (status) unlink(destination);
    }
    return status;
}
