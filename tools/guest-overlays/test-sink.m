#include "Sink.h"
extern int puts(const char *);
struct AudioBufferList {
  unsigned count;
  struct {
    unsigned channels;
    unsigned dataByteSize;
    void *data;
  } buffers[1];
};
int main(void) {
  @autoreleasepool {
    float samples[] = {0.25f, -0.5f};
    struct AudioBufferList list = {1, {{1, sizeof(samples), samples}}};
    unsigned long long timestamp[8] = {0};
    AVAudioSinkNode *sink = [[AVAudioSinkNode alloc]
        initWithReceiverBlock:^int(const struct AudioTimeStamp *ts,
                                   unsigned count,
                                   const struct AudioBufferList *audio) {
          return count == 2 && ((float *)audio->buffers[0].data)[1] == -0.5f
                     ? 42
                     : -1;
        }];
    if ([sink numberOfInputs] != 1 || [sink numberOfOutputs] != 0 ||
        [sink _receiveAt:0 frames:2 buffers:&list] != -50)
      return 2;
    if ([sink _receiveAt:(const struct AudioTimeStamp *)timestamp
                 frames:2
                buffers:&list] != 42)
      return 1;
    puts("AVAudioSinkNode received two synthetic samples");
  }
  return 0;
}
