// The NDK C APIs AndroidKit uses, plus the activity entry point. Empty on other platforms, so the
// package still builds on Linux for host tests.
#pragma once

#include <stdint.h>

#ifdef __ANDROID__
#include <android/asset_manager.h>
#include <android/bitmap.h>
#include <android/choreographer.h>
#include <android/configuration.h>
#include <android/font.h>
#include <android/font_matcher.h>
#include <android/imagedecoder.h>
#include <android/input.h>
#include <android/keycodes.h>
#include <android/log.h>
#include <android/looper.h>
#include <android/native_activity.h>
#include <android/native_window.h>
#include <android/rect.h>
#include <android/system_fonts.h>

/// The activity the system created. Set by `ANativeActivity_onCreate` just before it calls the app's
/// `main()`, which installs the activity callbacks and returns.
extern ANativeActivity *_Nullable auk_activity;
/// The state the system saved for the activity, if any, valid only during `main()`.
extern const void *_Nullable auk_saved_state;
extern size_t auk_saved_state_size;
/// Called instead of `main()` when the system creates another activity in a process whose `main()` already
/// ran (the activity was destroyed and recreated): the platform re-attaches to it. Set by NDKPlatform.
extern void (*_Nullable auk_activity_recreated)(ANativeActivity *_Nonnull activity);
/// The activity's `isFinishing()`, through JNI: 1 or 0, or -1 if it couldn't be called.
int auk_activity_is_finishing(ANativeActivity *_Nonnull activity);
/// The activity's `moveTaskToBack(true)`, through JNI: 1 if the task moved to the back.
int auk_activity_move_task_to_back(ANativeActivity *_Nonnull activity);
/// Accelerometer readings in m/s² (device axes) and seconds since boot, on the main thread (sensors.c).
typedef void (*auk_accelerometer_callback)(void *_Nullable context, float x, float y, float z, double timestamp);
/// 1 if the device has an accelerometer.
int auk_accelerometer_available(void);
/// Starts (or retimes) readings about every `interval_us` microseconds on the calling thread's looper; 1 on success.
int auk_accelerometer_start(int interval_us, auk_accelerometer_callback _Nonnull callback, void *_Nullable context);
void auk_accelerometer_stop(void);
#endif

/// The file descriptor that becomes readable when libdispatch's main queue has work. Poll it on the
/// main thread and call `auk_dispatch_drain_main_queue` when it fires.
int auk_dispatch_main_queue_fd(void);
/// Runs the blocks waiting on the main queue. Call only on the main thread.
void auk_dispatch_drain_main_queue(void);
/// Writes a line to logcat (Android) or standard error (elsewhere). `priority` is an `android_LogPriority`.
void auk_log(int priority, const char *_Nonnull tag, const char *_Nonnull message);
