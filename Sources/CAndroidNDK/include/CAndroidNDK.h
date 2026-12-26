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
#include <android/native_window_jni.h>
#include <android/rect.h>
#include <android/system_fonts.h>

/// The activity the system created. Set by `ANativeActivity_onCreate` just before it calls the app's
/// `main()`, which installs the activity callbacks and returns.
extern ANativeActivity *_Nullable auk_activity;
/// The process's Java VM, from the first activity. Unlike `auk_activity`, whose memory the system frees when
/// that activity is destroyed, it stays valid for the life of the process, so any thread may read it.
extern JavaVM *_Nullable auk_java_vm;
/// A copy of the first activity's `internalDataPath` (the app's private files directory), kept for the life of
/// the process like `auk_java_vm`.
extern const char *_Nullable auk_internal_data_path;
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
/// Compass input, on the main thread (sensors.c). `kind` 0 is a rotation vector (`values` x, y, z, w and the heading
/// accuracy in radians, -1 when unknown; `status` -1), 1 an accelerometer reading (m/s²), 2 a magnetometer reading (µT, with
/// `status` its `ASENSOR_STATUS_*`).
typedef void (*auk_heading_callback)(void *_Nullable context, int kind, const float *_Nonnull values, int count, int status);
/// 2 if the device has a rotation vector sensor and a magnetometer, 1 if it has an accelerometer and a magnetometer
/// only, else 0.
int auk_heading_available(void);
/// Starts the compass sensors about every `interval_us` microseconds on the calling thread's looper: the rotation
/// vector when there is one, else the accelerometer, and the magnetometer. Returns what `auk_heading_available` does
/// for what started, 0 when nothing did.
int auk_heading_start(int interval_us, auk_heading_callback _Nonnull callback, void *_Nullable context);
void auk_heading_stop(void);
#endif

/// The file descriptor that becomes readable when libdispatch's main queue has work. Poll it on the
/// main thread and call `auk_dispatch_drain_main_queue` when it fires.
int auk_dispatch_main_queue_fd(void);
/// Runs the blocks waiting on the main queue. Call only on the main thread.
void auk_dispatch_drain_main_queue(void);
/// Writes a line to logcat (Android) or standard error (elsewhere). `priority` is an `android_LogPriority`.
void auk_log(int priority, const char *_Nonnull tag, const char *_Nonnull message);
/// 1 if the system is recording a trace (Perfetto or systrace) the app's sections show up in.
int auk_trace_enabled(void);
/// A section of the calling thread's trace that begins and ends at once, for a point event.
void auk_trace_instant(const char *_Nonnull name);
/// Begins and ends an interval of the trace that may cross threads; `cookie` pairs the two.
void auk_trace_begin_async(const char *_Nonnull name, int32_t cookie);
void auk_trace_end_async(const char *_Nonnull name, int32_t cookie);
