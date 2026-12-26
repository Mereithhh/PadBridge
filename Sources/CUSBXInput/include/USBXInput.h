#ifndef USB_XINPUT_H
#define USB_XINPUT_H

#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    bool connected;
    uint16_t vendor_id;
    uint16_t product_id;
    uint8_t poll_interval_ms;
    char product_name[128];
} USBXInputDeviceInfo;

typedef struct {
    uint64_t timestamp_ns;
    uint32_t raw_len;
    uint8_t raw[32];

    bool valid_xinput;
    uint16_t buttons_mask; // low byte = buf[2], high byte = buf[3]
    uint8_t left_trigger;  // 0..255
    uint8_t right_trigger; // 0..255
    int16_t lx;            // -32768..32767 (right positive)
    int16_t ly;            // -32768..32767 (up positive)
    int16_t rx;            // -32768..32767 (right positive)
    int16_t ry;            // -32768..32767 (up positive)
} USBXInputReport;

typedef void (*USBXInputReportCallback)(const USBXInputReport *report, void *context);
typedef void (*USBXInputStatusCallback)(const USBXInputDeviceInfo *info, void *context);

typedef struct USBXInputHandle USBXInputHandle;

USBXInputHandle *usb_xinput_create(USBXInputReportCallback report_cb,
                                   USBXInputStatusCallback status_cb,
                                   void *context);
void usb_xinput_start(USBXInputHandle *handle);
void usb_xinput_stop(USBXInputHandle *handle);
void usb_xinput_destroy(USBXInputHandle *handle);
bool usb_xinput_set_rumble(USBXInputHandle *handle, uint8_t left_motor, uint8_t right_motor);
bool usb_xinput_send_led(USBXInputHandle *handle, uint8_t pattern);
uint64_t usb_xinput_now_ns(void);

#ifdef __cplusplus
}
#endif

#endif
