#include "IOKitHIDBridge.h"
#include <IOKit/IOKitLib.h>
#include <IOKit/hidsystem/IOHIDLib.h>
#include <IOKit/hidsystem/IOHIDParameter.h>
#include <dlfcn.h>
#include <mach/mach.h>
#include <os/lock.h>
#include <string.h>

typedef MSHIDClientRef (*IOHIDEventSystemClientCreateFn)(CFAllocatorRef);
typedef CFArrayRef (*IOHIDEventSystemClientCopyServicesFn)(MSHIDClientRef);
typedef CFTypeRef (*IOHIDEventSystemClientCopyPropertyFn)(MSHIDClientRef, CFStringRef);
typedef Boolean (*IOHIDEventSystemClientSetPropertyFn)(MSHIDClientRef, CFStringRef, CFTypeRef);
typedef CFTypeRef (*IOHIDServiceClientCopyPropertyFn)(MSHIDServiceRef, CFStringRef);
typedef Boolean (*IOHIDServiceClientSetPropertyFn)(MSHIDServiceRef, CFStringRef, CFTypeRef);
typedef CFTypeRef (*IOHIDServiceClientGetRegistryIDFn)(MSHIDServiceRef);

static void *g_iokit_handle = NULL;
static IOHIDEventSystemClientCreateFn g_client_create = NULL;
static IOHIDEventSystemClientCopyServicesFn g_client_copy_services = NULL;
static IOHIDEventSystemClientCopyPropertyFn g_client_copy_property = NULL;
static IOHIDEventSystemClientSetPropertyFn g_client_set_property = NULL;
static IOHIDServiceClientCopyPropertyFn g_service_copy_property = NULL;
static IOHIDServiceClientSetPropertyFn g_service_set_property = NULL;
static IOHIDServiceClientGetRegistryIDFn g_service_get_registry_id = NULL;

static void ensure_iokit_symbols(void) {
    if (g_iokit_handle != NULL) {
        return;
    }
    g_iokit_handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    if (g_iokit_handle == NULL) {
        return;
    }
    g_client_create = (IOHIDEventSystemClientCreateFn)dlsym(g_iokit_handle, "IOHIDEventSystemClientCreate");
    g_client_copy_services = (IOHIDEventSystemClientCopyServicesFn)dlsym(g_iokit_handle, "IOHIDEventSystemClientCopyServices");
    g_client_copy_property = (IOHIDEventSystemClientCopyPropertyFn)dlsym(g_iokit_handle, "IOHIDEventSystemClientCopyProperty");
    g_client_set_property = (IOHIDEventSystemClientSetPropertyFn)dlsym(g_iokit_handle, "IOHIDEventSystemClientSetProperty");
    g_service_copy_property = (IOHIDServiceClientCopyPropertyFn)dlsym(g_iokit_handle, "IOHIDServiceClientCopyProperty");
    g_service_set_property = (IOHIDServiceClientSetPropertyFn)dlsym(g_iokit_handle, "IOHIDServiceClientSetProperty");
    g_service_get_registry_id = (IOHIDServiceClientGetRegistryIDFn)dlsym(g_iokit_handle, "IOHIDServiceClientGetRegistryID");
}

MSHIDClientRef mshid_client_create(void) {
    ensure_iokit_symbols();
    if (g_client_create == NULL) {
        return NULL;
    }
    return g_client_create(kCFAllocatorDefault);
}

void mshid_release_ref(const void *ref) {
    if (ref != NULL) {
        CFRelease(ref);
    }
}

CFArrayRef mshid_client_copy_services(MSHIDClientRef client) {
    ensure_iokit_symbols();
    if (client == NULL || g_client_copy_services == NULL) {
        return NULL;
    }
    return g_client_copy_services(client);
}

CFTypeRef mshid_client_copy_property(MSHIDClientRef client, CFStringRef key) {
    ensure_iokit_symbols();
    if (client == NULL || key == NULL || g_client_copy_property == NULL) {
        return NULL;
    }
    return g_client_copy_property(client, key);
}

bool mshid_client_set_property(MSHIDClientRef client, CFStringRef key, CFTypeRef value) {
    ensure_iokit_symbols();
    if (client == NULL || key == NULL || value == NULL || g_client_set_property == NULL) {
        return false;
    }
    return g_client_set_property(client, key, value) != 0;
}

CFTypeRef mshid_service_copy_property(MSHIDServiceRef service, CFStringRef key) {
    ensure_iokit_symbols();
    if (service == NULL || key == NULL || g_service_copy_property == NULL) {
        return NULL;
    }
    return g_service_copy_property(service, key);
}

bool mshid_service_set_property(MSHIDServiceRef service, CFStringRef key, CFTypeRef value) {
    ensure_iokit_symbols();
    if (service == NULL || key == NULL || value == NULL || g_service_set_property == NULL) {
        return false;
    }
    return g_service_set_property(service, key, value) != 0;
}

CFTypeRef mshid_service_get_registry_id(MSHIDServiceRef service) {
    ensure_iokit_symbols();
    if (service == NULL || g_service_get_registry_id == NULL) {
        return NULL;
    }
    return g_service_get_registry_id(service);
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static io_connect_t open_hid_param_connect(void) {
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass));
    if (service == IO_OBJECT_NULL) {
        return IO_OBJECT_NULL;
    }
    io_connect_t connect = IO_OBJECT_NULL;
    kern_return_t kr = IOServiceOpen(service, mach_task_self_, kIOHIDParamConnectType, &connect);
    IOObjectRelease(service);
    if (kr != KERN_SUCCESS) {
        return IO_OBJECT_NULL;
    }
    return connect;
}

bool mshid_get_legacy_mouse_acceleration(double *outValue) {
    if (outValue == NULL) {
        return false;
    }
    io_connect_t connect = open_hid_param_connect();
    if (connect == IO_OBJECT_NULL) {
        return false;
    }
    double val = 0.0;
    kern_return_t kr = IOHIDGetAccelerationWithKey(connect, CFSTR(kIOHIDMouseAccelerationType), &val);
    IOServiceClose(connect);
    if (kr != KERN_SUCCESS) {
        return false;
    }
    *outValue = val;
    return true;
}

bool mshid_set_legacy_mouse_acceleration(double value) {
    io_connect_t connect = open_hid_param_connect();
    if (connect == IO_OBJECT_NULL) {
        return false;
    }
    kern_return_t kr = IOHIDSetAccelerationWithKey(connect, CFSTR(kIOHIDMouseAccelerationType), value);
    IOServiceClose(connect);
    return kr == KERN_SUCCESS;
}

#pragma clang diagnostic pop

// MARK: - MultitouchSupport Bridge (Magic Mouse)

typedef const void *MSMTDeviceRef;

typedef struct {
    float x;
    float y;
} MSMTPoint;

typedef struct {
    MSMTPoint position;
    MSMTPoint velocity;
} MSMTVector;

typedef struct {
    int32_t frame;
    double timestamp;
    int32_t identifier;
    int32_t state;
    int32_t fingerID;
    int32_t handID;
    MSMTVector normalized;
    float size;
    int32_t zero1;
    float angle;
    float majorAxis;
    float minorAxis;
    MSMTVector absolute;
    int32_t zero2;
    int32_t zero3;
    float density;
} MSMTRawTouch;

_Static_assert(sizeof(MSMTRawTouch) == 96, "MSMTRawTouch must be 96 bytes on 64-bit macOS");

typedef void (*MSMTInternalFrameFn)(
    MSMTDeviceRef device,
    const MSMTRawTouch *touches,
    int32_t numTouches,
    double timestamp,
    int32_t frame
);

typedef CFArrayRef (*MTDeviceCreateListFn)(void);
typedef int (*MTDeviceStartFn)(MSMTDeviceRef, int);
typedef int (*MTDeviceStopFn)(MSMTDeviceRef);
typedef bool (*MTDeviceIsBuiltInFn)(MSMTDeviceRef);
typedef int (*MTDeviceGetFamilyIDFn)(MSMTDeviceRef, int *);
typedef int (*MTDeviceGetDeviceIDFn)(MSMTDeviceRef, uint64_t *);
typedef int (*MTDeviceGetSurfaceDimsFn)(MSMTDeviceRef, int *, int *);
typedef int (*MTRegisterContactFrameCallbackFn)(MSMTDeviceRef, MSMTInternalFrameFn);
typedef int (*MTUnregisterContactFrameCallbackFn)(MSMTDeviceRef, MSMTInternalFrameFn);

static void *g_mt_handle = NULL;
static MTDeviceCreateListFn g_mt_create_list = NULL;
static MTDeviceStartFn g_mt_start = NULL;
static MTDeviceStopFn g_mt_stop = NULL;
static MTDeviceIsBuiltInFn g_mt_is_built_in = NULL;
static MTDeviceGetFamilyIDFn g_mt_get_family_id = NULL;
static MTDeviceGetDeviceIDFn g_mt_get_device_id = NULL;
static MTDeviceGetSurfaceDimsFn g_mt_get_surface_dims = NULL;
static MTRegisterContactFrameCallbackFn g_mt_register_cb = NULL;
static MTUnregisterContactFrameCallbackFn g_mt_unregister_cb = NULL;

#define MS_MAX_MT_DEVICES 8
static os_unfair_lock g_mt_lock = OS_UNFAIR_LOCK_INIT;
static MSMTFrameCallback g_mt_user_callback = NULL;
static void *g_mt_user_context = NULL;
static MSMTDeviceRef g_mt_devices[MS_MAX_MT_DEVICES];
static int32_t g_mt_device_count = 0;

static void ensure_mt_symbols(void) {
    if (g_mt_handle != NULL) {
        return;
    }
    g_mt_handle = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY);
    if (g_mt_handle == NULL) {
        return;
    }
    g_mt_create_list = (MTDeviceCreateListFn)dlsym(g_mt_handle, "MTDeviceCreateList");
    g_mt_start = (MTDeviceStartFn)dlsym(g_mt_handle, "MTDeviceStart");
    g_mt_stop = (MTDeviceStopFn)dlsym(g_mt_handle, "MTDeviceStop");
    g_mt_is_built_in = (MTDeviceIsBuiltInFn)dlsym(g_mt_handle, "MTDeviceIsBuiltIn");
    g_mt_get_family_id = (MTDeviceGetFamilyIDFn)dlsym(g_mt_handle, "MTDeviceGetFamilyID");
    g_mt_get_device_id = (MTDeviceGetDeviceIDFn)dlsym(g_mt_handle, "MTDeviceGetDeviceID");
    g_mt_get_surface_dims = (MTDeviceGetSurfaceDimsFn)dlsym(g_mt_handle, "MTDeviceGetSensorSurfaceDimensions");
    g_mt_register_cb = (MTRegisterContactFrameCallbackFn)dlsym(g_mt_handle, "MTRegisterContactFrameCallback");
    g_mt_unregister_cb = (MTUnregisterContactFrameCallbackFn)dlsym(g_mt_handle, "MTUnregisterContactFrameCallback");
}

static bool is_external_magic_mouse(MSMTDeviceRef dev) {
    if (dev == NULL || g_mt_is_built_in == NULL) {
        return false;
    }
    if (g_mt_is_built_in(dev)) {
        return false;
    }
    int family_id = 0;
    if (g_mt_get_family_id != NULL && g_mt_get_family_id(dev, &family_id) == 0 && family_id == 112) {
        return true;
    }
    int w = 0;
    int h = 0;
    if (g_mt_get_surface_dims != NULL && g_mt_get_surface_dims(dev, &w, &h) == 0 && w > 0 && h > w) {
        return true;
    }
    return false;
}

static void mt_internal_frame_callback(
    MSMTDeviceRef device,
    const MSMTRawTouch *touches,
    int32_t numTouches,
    double timestamp,
    int32_t frame
) {
    (void)frame;
    MSMTTouchPoint active[16];
    int32_t activeCount = 0;

    if (touches != NULL && numTouches > 0) {
        int32_t limit = numTouches < 16 ? numTouches : 16;
        for (int32_t i = 0; i < limit; i++) {
            int32_t st = touches[i].state;
            if (st != 0 && st != 7) {
                active[activeCount].identifier = touches[i].identifier;
                active[activeCount].state = st;
                active[activeCount].x = touches[i].normalized.position.x;
                active[activeCount].y = touches[i].normalized.position.y;
                activeCount++;
            }
        }
    }

    uint64_t devID = 0;
    if (device != NULL && g_mt_get_device_id != NULL) {
        g_mt_get_device_id(device, &devID);
    }

    os_unfair_lock_lock(&g_mt_lock);
    MSMTFrameCallback cb = g_mt_user_callback;
    void *ctx = g_mt_user_context;
    os_unfair_lock_unlock(&g_mt_lock);

    if (cb != NULL) {
        cb(devID, active, activeCount, timestamp, ctx);
    }
}

int32_t msmt_magic_mouse_device_count(void) {
    ensure_mt_symbols();
    if (g_mt_create_list == NULL) {
        return 0;
    }
    CFArrayRef list = g_mt_create_list();
    if (list == NULL) {
        return 0;
    }
    CFIndex total = CFArrayGetCount(list);
    int32_t count = 0;
    for (CFIndex i = 0; i < total; i++) {
        MSMTDeviceRef dev = (MSMTDeviceRef)CFArrayGetValueAtIndex(list, i);
        if (is_external_magic_mouse(dev)) {
            count++;
        }
    }
    CFRelease(list);
    return count;
}

void msmt_stop_magic_mouse_monitoring(void) {
    ensure_mt_symbols();

    MSMTDeviceRef devicesToStop[MS_MAX_MT_DEVICES];
    int32_t stopCount = 0;

    os_unfair_lock_lock(&g_mt_lock);
    g_mt_user_callback = NULL;
    g_mt_user_context = NULL;
    stopCount = g_mt_device_count;
    for (int32_t i = 0; i < stopCount; i++) {
        devicesToStop[i] = g_mt_devices[i];
        g_mt_devices[i] = NULL;
    }
    g_mt_device_count = 0;
    os_unfair_lock_unlock(&g_mt_lock);

    for (int32_t i = 0; i < stopCount; i++) {
        MSMTDeviceRef dev = devicesToStop[i];
        if (dev == NULL) {
            continue;
        }
        if (g_mt_unregister_cb != NULL) {
            g_mt_unregister_cb(dev, mt_internal_frame_callback);
        }
        if (g_mt_stop != NULL) {
            g_mt_stop(dev);
        }
        CFRelease(dev);
    }
}

int32_t msmt_start_magic_mouse_monitoring(MSMTFrameCallback callback, void *context) {
    msmt_stop_magic_mouse_monitoring();
    ensure_mt_symbols();

    if (callback == NULL || g_mt_create_list == NULL || g_mt_start == NULL || g_mt_register_cb == NULL) {
        return 0;
    }

    CFArrayRef list = g_mt_create_list();
    if (list == NULL) {
        return 0;
    }

    MSMTDeviceRef started[MS_MAX_MT_DEVICES];
    int32_t startedCount = 0;

    CFIndex total = CFArrayGetCount(list);
    for (CFIndex i = 0; i < total && startedCount < MS_MAX_MT_DEVICES; i++) {
        MSMTDeviceRef dev = (MSMTDeviceRef)CFArrayGetValueAtIndex(list, i);
        if (!is_external_magic_mouse(dev)) {
            continue;
        }
        CFRetain(dev);
        started[startedCount++] = dev;
    }
    CFRelease(list);

    if (startedCount == 0) {
        return 0;
    }

    os_unfair_lock_lock(&g_mt_lock);
    g_mt_user_callback = callback;
    g_mt_user_context = context;
    for (int32_t i = 0; i < startedCount; i++) {
        g_mt_devices[i] = started[i];
    }
    g_mt_device_count = startedCount;
    os_unfair_lock_unlock(&g_mt_lock);

    for (int32_t i = 0; i < startedCount; i++) {
        g_mt_register_cb(started[i], mt_internal_frame_callback);
        g_mt_start(started[i], 0);
    }

    return startedCount;
}

typedef int32_t (*CoreDockSendNotificationFn)(CFStringRef, void *);
static void *g_appsvc_handle = NULL;
static CoreDockSendNotificationFn g_core_dock_send = NULL;

bool mshid_send_dock_notification(CFStringRef notification) {
    if (notification == NULL) {
        return false;
    }
    if (g_appsvc_handle == NULL) {
        g_appsvc_handle = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY);
        if (g_appsvc_handle != NULL) {
            g_core_dock_send = (CoreDockSendNotificationFn)dlsym(g_appsvc_handle, "CoreDockSendNotification");
        }
    }
    if (g_core_dock_send == NULL) {
        return false;
    }
    (void)g_core_dock_send(notification, NULL);
    return true;
}
