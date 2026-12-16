#include "CAndroidNDK.h"

#ifdef __ANDROID__
#include <android/looper.h>
#include <android/sensor.h>
#include <fcntl.h>
#include <string.h>
#include <unistd.h>

// The accelerometer, read on the main thread's looper for UIKit's motion effects and shake events.

static ASensorEventQueue *auk_accel_queue = NULL;
static const ASensor *auk_accel_sensor = NULL;
static auk_accelerometer_callback auk_accel_callback = NULL;
static void *auk_accel_context = NULL;

static ASensorManager *auk_sensor_manager(void) {
    static ASensorManager *manager = NULL;
    if (manager) return manager;
    // The package name is the process name (`/proc/self/cmdline`), which is what the manager wants.
    char name[256] = {0};
    int fd = open("/proc/self/cmdline", O_RDONLY);
    if (fd >= 0) {
        ssize_t n = read(fd, name, sizeof name - 1);
        if (n < 0) name[0] = 0;
        close(fd);
    }
    manager = ASensorManager_getInstanceForPackage(name);
    return manager;
}

static int auk_accel_events(int fd, int events, void *data) {
    (void)fd; (void)events; (void)data;
    if (!auk_accel_queue) return 0;
    ASensorEvent event;
    while (ASensorEventQueue_getEvents(auk_accel_queue, &event, 1) > 0) {
        if (event.type == ASENSOR_TYPE_ACCELEROMETER && auk_accel_callback) {
            auk_accel_callback(auk_accel_context, event.acceleration.x, event.acceleration.y, event.acceleration.z,
                               (double)event.timestamp / 1e9);
        }
    }
    return 1;
}

int auk_accelerometer_available(void) {
    ASensorManager *manager = auk_sensor_manager();
    return manager && ASensorManager_getDefaultSensor(manager, ASENSOR_TYPE_ACCELEROMETER) ? 1 : 0;
}

int auk_accelerometer_start(int interval_us, auk_accelerometer_callback callback, void *context) {
    auk_accel_callback = callback;
    auk_accel_context = context;
    ASensorManager *manager = auk_sensor_manager();
    if (!manager) return 0;
    if (!auk_accel_sensor) auk_accel_sensor = ASensorManager_getDefaultSensor(manager, ASENSOR_TYPE_ACCELEROMETER);
    if (!auk_accel_sensor) return 0;
    if (!auk_accel_queue) {
        ALooper *looper = ALooper_forThread();
        if (!looper) return 0;
        auk_accel_queue = ASensorManager_createEventQueue(manager, looper, ALOOPER_POLL_CALLBACK, auk_accel_events, NULL);
        if (!auk_accel_queue) return 0;
    } else {
        ASensorEventQueue_disableSensor(auk_accel_queue, auk_accel_sensor);
    }
    int minimum = ASensor_getMinDelay(auk_accel_sensor);
    if (interval_us < minimum) interval_us = minimum;
    if (ASensorEventQueue_registerSensor(auk_accel_queue, auk_accel_sensor, interval_us, 0) < 0) {
        ASensorEventQueue_enableSensor(auk_accel_queue, auk_accel_sensor);
        ASensorEventQueue_setEventRate(auk_accel_queue, auk_accel_sensor, interval_us);
    }
    return 1;
}

void auk_accelerometer_stop(void) {
    auk_accel_callback = NULL;
    auk_accel_context = NULL;
    if (auk_accel_queue && auk_accel_sensor) ASensorEventQueue_disableSensor(auk_accel_queue, auk_accel_sensor);
}
#endif
