#include "IOKitHIDBridge.h"
#include <IOKit/IOKitLib.h>
#include <IOKit/hidsystem/IOHIDLib.h>
#include <IOKit/hidsystem/IOHIDParameter.h>
#include <dlfcn.h>
#include <mach/mach.h>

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
