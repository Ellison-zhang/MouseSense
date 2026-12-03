#ifndef IOKIT_HID_BRIDGE_H
#define IOKIT_HID_BRIDGE_H

#include <CoreFoundation/CoreFoundation.h>
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef const void *MSHIDClientRef;
typedef const void *MSHIDServiceRef;

MSHIDClientRef _Nullable mshid_client_create(void);
void mshid_release_ref(const void * _Nullable ref);

CFArrayRef _Nullable mshid_client_copy_services(MSHIDClientRef _Nonnull client) CF_RETURNS_RETAINED;

CFTypeRef _Nullable mshid_client_copy_property(MSHIDClientRef _Nonnull client, CFStringRef _Nonnull key) CF_RETURNS_RETAINED;
bool mshid_client_set_property(MSHIDClientRef _Nonnull client, CFStringRef _Nonnull key, CFTypeRef _Nonnull value);

CFTypeRef _Nullable mshid_service_copy_property(MSHIDServiceRef _Nonnull service, CFStringRef _Nonnull key) CF_RETURNS_RETAINED;
bool mshid_service_set_property(MSHIDServiceRef _Nonnull service, CFStringRef _Nonnull key, CFTypeRef _Nonnull value);
CFTypeRef _Nullable mshid_service_get_registry_id(MSHIDServiceRef _Nonnull service);

bool mshid_get_legacy_mouse_acceleration(double * _Nonnull outValue);
bool mshid_set_legacy_mouse_acceleration(double value);

#ifdef __cplusplus
}
#endif

#endif /* IOKIT_HID_BRIDGE_H */
