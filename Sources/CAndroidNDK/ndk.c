#include "CAndroidNDK.h"

#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

// libdispatch's hooks for the run loop that services the main queue (CoreFoundation uses the same ones).
extern int _dispatch_get_main_queue_handle_4CF(void);
extern void _dispatch_main_queue_callback_4CF(void *msg);

int auk_dispatch_main_queue_fd(void) {
    int fd = _dispatch_get_main_queue_handle_4CF();
    // libdispatch makes it an eventfd; make sure a read never blocks.
    int flags = fcntl(fd, F_GETFL);
    if (flags >= 0 && !(flags & O_NONBLOCK)) fcntl(fd, F_SETFL, flags | O_NONBLOCK);
    return fd;
}

void auk_dispatch_drain_main_queue(void) {
    // Reset the eventfd first, so a looper that polls it level-triggered doesn't wake again for work
    // this drain already ran. libdispatch writes to it again for anything enqueued meanwhile.
    uint64_t value;
    ssize_t ignored = read(_dispatch_get_main_queue_handle_4CF(), &value, sizeof value);
    (void)ignored;
    _dispatch_main_queue_callback_4CF(NULL);
}

#ifdef __ANDROID__

#include <android/trace.h>

ANativeActivity *auk_activity = NULL;
JavaVM *auk_java_vm = NULL;
const char *auk_internal_data_path = NULL;
const void *auk_saved_state = NULL;
size_t auk_saved_state_size = 0;

void auk_log(int priority, const char *tag, const char *message) {
    __android_log_write(priority, tag, message);
}

int auk_trace_enabled(void) { return ATrace_isEnabled() ? 1 : 0; }

void auk_trace_instant(const char *name) {
    ATrace_beginSection(name);
    ATrace_endSection();
}

void auk_trace_begin_async(const char *name, int32_t cookie) { ATrace_beginAsyncSection(name, cookie); }

void auk_trace_end_async(const char *name, int32_t cookie) { ATrace_endAsyncSection(name, cookie); }

// The app's entry point: the `main` that Swift generates for its `@main` type. The app is linked as
// libmain.so, so this is the app's own symbol.
extern int main(int argc, char **argv) __attribute__((weak));

void (*auk_activity_recreated)(ANativeActivity *activity) = NULL;

int auk_activity_is_finishing(ANativeActivity *activity) {
    JNIEnv *env = activity->env;
    if (!env || !activity->clazz) return -1;
    int result = -1;
    jclass cls = (*env)->GetObjectClass(env, activity->clazz);
    jmethodID method = cls ? (*env)->GetMethodID(env, cls, "isFinishing", "()Z") : NULL;
    if (method) {
        jboolean finishing = (*env)->CallBooleanMethod(env, activity->clazz, method);
        if (!(*env)->ExceptionCheck(env)) result = finishing ? 1 : 0;
    }
    if ((*env)->ExceptionCheck(env)) (*env)->ExceptionClear(env);
    if (cls) (*env)->DeleteLocalRef(env, cls);
    return result;
}

int auk_activity_move_task_to_back(ANativeActivity *activity) {
    JNIEnv *env = activity->env;
    if (!env || !activity->clazz) return 0;
    int result = 0;
    jclass cls = (*env)->GetObjectClass(env, activity->clazz);
    jmethodID method = cls ? (*env)->GetMethodID(env, cls, "moveTaskToBack", "(Z)Z") : NULL;
    if (method) {
        jboolean moved = (*env)->CallBooleanMethod(env, activity->clazz, method, JNI_TRUE);
        if (!(*env)->ExceptionCheck(env)) result = moved ? 1 : 0;
    }
    if ((*env)->ExceptionCheck(env)) (*env)->ExceptionClear(env);
    if (cls) (*env)->DeleteLocalRef(env, cls);
    return result;
}

// NativeActivity calls this on the process's main thread, the one libdispatch treats as main, so
// UIKit runs here: `main()` sets up the app, attaches its event sources to this thread's looper and
// returns, and the activity's looper then drives everything. `main()` runs once a process: when the
// system destroys the activity and creates another in the same process (a configuration change the
// manifest doesn't handle, "Don't keep activities", or a relaunch after back), the running app moves to
// the new activity instead.
// NDKPlatform's (NDKPlatform+MainBundle.swift): lays out the app's bundle and makes it Bundle.main, which must happen
// before the app's code first asks for Bundle.main. Weak, so an app without NDKPlatform still links.
extern void auk_prepare_main_bundle(ANativeActivity *activity) __attribute__((weak));

__attribute__((visibility("default")))
void ANativeActivity_onCreate(ANativeActivity *activity, void *savedState, size_t savedStateSize) {
    static int main_ran = 0;
    auk_activity = activity;
    // The VM and the files directory are the same for every activity of the process; keep them where they
    // outlive this activity's struct.
    if (!auk_java_vm) auk_java_vm = activity->vm;
    if (!auk_internal_data_path && activity->internalDataPath) auk_internal_data_path = strdup(activity->internalDataPath);
    auk_saved_state = savedState;
    auk_saved_state_size = savedStateSize;
    if (main_ran) {
        if (auk_activity_recreated) {
            auk_activity_recreated(activity);
        } else {
            __android_log_write(ANDROID_LOG_ERROR, "UIKit", "A new activity was created, but UIKit isn't running to attach to it");
        }
    } else if (main) {
        main_ran = 1;
        if (auk_prepare_main_bundle) auk_prepare_main_bundle(activity);
        static char name[] = "main";
        char *argv[] = { name, NULL };
        main(1, argv);
    } else {
        __android_log_write(ANDROID_LOG_FATAL, "UIKit", "libmain.so has no main(): mark the app delegate @main");
    }
    auk_saved_state = NULL;
    auk_saved_state_size = 0;
}

#else

void auk_log(int priority, const char *tag, const char *message) {
    (void)priority;
    fprintf(stderr, "%s: %s\n", tag, message);
}

int auk_trace_enabled(void) { return 0; }
void auk_trace_instant(const char *name) { (void)name; }
void auk_trace_begin_async(const char *name, int32_t cookie) { (void)name; (void)cookie; }
void auk_trace_end_async(const char *name, int32_t cookie) { (void)name; (void)cookie; }

#endif
