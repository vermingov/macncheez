// SPDX-License-Identifier: GPL-3.0-or-later
#import <AVFAudio/AVAudioApplication.h>
extern int puts(const char *);
extern void dispatch_main(void);
extern void exit(int) __attribute__((noreturn));

int main(void) {
  @autoreleasepool {
    AVAudioApplication *app = [AVAudioApplication sharedInstance];
    if (!app || app != [AVAudioApplication sharedInstance] ||
        app.isInputMuted || app.recordPermission != AVAudioApplicationRecordPermissionUndetermined)
      return 1;
    NSError *error = 0;
    if ([app setInputMuted:1 error:&error] || !error || app.isInputMuted)
      return 2;
    __block int calls = 0;
    if (![app setInputMuteStateChangeHandler:^BOOL(BOOL mute) {
          calls++;
          return mute;
        } error:0] || ![app setInputMuted:1 error:0] || !app.isInputMuted)
      return 3;
    if ([app setInputMuted:0 error:0] || !app.isInputMuted || calls != 2)
      return 4;
    [app setInputMuteStateChangeHandler:0 error:0];
    // This test executable has no usage description. It must not prompt,
    // start a microphone, or report consent.
    [AVAudioApplication requestRecordPermissionWithCompletionHandler:^(BOOL granted) {
      if (granted || app.recordPermission != AVAudioApplicationRecordPermissionDenied)
        exit(5);
      puts("Audio application mute callback and missing-purpose denial passed");
      exit(0);
    }];
    dispatch_main();
  }
}
