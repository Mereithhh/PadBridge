#include "USBXInput.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <pthread.h>
#include <pthread/qos.h>
#include <unistd.h>
#include <mach/mach_time.h>

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/IOMessage.h>
#include <IOKit/usb/IOUSBLib.h>

struct USBXInputHandle {
    USBXInputReportCallback report_cb;
    USBXInputStatusCallback status_cb;
    void *context;

    pthread_t thread;
    bool running;
    bool stop_requested;
    pthread_mutex_t lock;

    CFRunLoopRef run_loop;
    IONotificationPortRef notify_port;
    io_iterator_t added_iter;
    io_object_t removal_notify;

    IOUSBInterfaceInterface300 **intf;
    CFRunLoopSourceRef async_source;
    UInt8 in_pipe;
    UInt8 out_pipe;
    UInt16 in_max_pkt;
    uint8_t read_buf[32];

    USBXInputDeviceInfo info;
};

uint64_t usb_xinput_now_ns(void) {
    static mach_timebase_info_data_t tb = {0, 0};
    if (tb.denom == 0) {
        mach_timebase_info(&tb);
    }
    uint64_t t = mach_continuous_time();
    return (t * tb.numer) / tb.denom;
}

static void notify_status(USBXInputHandle *h) {
    USBXInputDeviceInfo copy;
    pthread_mutex_lock(&h->lock);
    copy = h->info;
    pthread_mutex_unlock(&h->lock);
    if (h->status_cb) {
        h->status_cb(&copy, h->context);
    }
}

static void close_current_interface(USBXInputHandle *h) {
    pthread_mutex_lock(&h->lock);
    IOUSBInterfaceInterface300 **intf = h->intf;
    CFRunLoopSourceRef src = h->async_source;
    io_object_t rem = h->removal_notify;
    UInt8 in_pipe = h->in_pipe;

    h->intf = NULL;
    h->async_source = NULL;
    h->removal_notify = 0;
    h->in_pipe = 0;
    h->out_pipe = 0;
    h->in_max_pkt = 0;
    memset(&h->info, 0, sizeof(h->info));
    pthread_mutex_unlock(&h->lock);

    if (rem) {
        IOObjectRelease(rem);
    }
    if (src && h->run_loop) {
        CFRunLoopRemoveSource(h->run_loop, src, kCFRunLoopDefaultMode);
        CFRelease(src);
    }
    if (intf) {
        if (in_pipe) {
            (*intf)->AbortPipe(intf, in_pipe);
        }
        (*intf)->USBInterfaceClose(intf);
        (*intf)->Release(intf);
    }
    notify_status(h);
}

static void read_complete_cb(void *refCon, IOReturn result, void *arg0) {
    USBXInputHandle *h = (USBXInputHandle *)refCon;
    if (!h || h->stop_requested) return;

    UInt32 size = (UInt32)(uintptr_t)arg0;

    if (result == kIOReturnSuccess && size > 0) {
        USBXInputReport rep;
        memset(&rep, 0, sizeof(rep));
        rep.timestamp_ns = usb_xinput_now_ns();
        rep.raw_len = size > 32 ? 32 : size;
        memcpy(rep.raw, h->read_buf, rep.raw_len);

        // Standard Xbox 360 wired XInput report: 20 bytes, header 0x00 0x14
        if (rep.raw_len >= 14 && rep.raw[0] == 0x00 && rep.raw[1] == 0x14) {
            rep.valid_xinput = true;
            rep.buttons_mask = (uint16_t)rep.raw[2] | ((uint16_t)rep.raw[3] << 8);
            rep.left_trigger = rep.raw[4];
            rep.right_trigger = rep.raw[5];
            rep.lx = (int16_t)((uint16_t)rep.raw[6] | ((uint16_t)rep.raw[7] << 8));
            rep.ly = (int16_t)((uint16_t)rep.raw[8] | ((uint16_t)rep.raw[9] << 8));
            rep.rx = (int16_t)((uint16_t)rep.raw[10] | ((uint16_t)rep.raw[11] << 8));
            rep.ry = (int16_t)((uint16_t)rep.raw[12] | ((uint16_t)rep.raw[13] << 8));
        }

        if (h->report_cb) {
            h->report_cb(&rep, h->context);
        }
    } else if (result == kIOReturnAborted || result == kIOReturnNoDevice || result == kIOReturnNotResponding) {
        return;
    }

    pthread_mutex_lock(&h->lock);
    IOUSBInterfaceInterface300 **intf = h->intf;
    UInt8 pipe = h->in_pipe;
    UInt32 reqSize = h->in_max_pkt > 0 && h->in_max_pkt <= 32 ? h->in_max_pkt : 32;
    pthread_mutex_unlock(&h->lock);

    if (intf && pipe && !h->stop_requested) {
        IOReturn kr = (*intf)->ReadPipeAsync(intf, pipe, h->read_buf, reqSize, read_complete_cb, h);
        if (kr == kIOReturnNoDevice || kr == kIOReturnNotResponding) {
            close_current_interface(h);
        }
    }
}

static void device_removed_cb(void *refCon, io_service_t service, natural_t messageType, void *messageArgument) {
    (void)service; (void)messageArgument;
    USBXInputHandle *h = (USBXInputHandle *)refCon;
    if (messageType == kIOMessageServiceIsTerminated) {
        close_current_interface(h);
    }
}

static void copy_string_prop(io_service_t service, CFStringRef key, char *out, size_t out_size) {
    out[0] = '\0';
    CFTypeRef ref = IORegistryEntryCreateCFProperty(service, key, kCFAllocatorDefault, 0);
    if (!ref) return;
    if (CFGetTypeID(ref) == CFStringGetTypeID()) {
        CFStringGetCString((CFStringRef)ref, out, (CFIndex)out_size, kCFStringEncodingUTF8);
    }
    CFRelease(ref);
}

static bool try_attach_device(USBXInputHandle *h, io_service_t usbDevice) {
    if (h->intf != NULL) return false;

    IOCFPlugInInterface **plug = NULL;
    SInt32 score = 0;
    if (IOCreatePlugInInterfaceForService(usbDevice, kIOUSBDeviceUserClientTypeID,
                                          kIOCFPlugInInterfaceID, &plug, &score) != kIOReturnSuccess || !plug) {
        return false;
    }

    IOUSBDeviceInterface300 **devIntf = NULL;
    HRESULT res = (*plug)->QueryInterface(plug, CFUUIDGetUUIDBytes(kIOUSBDeviceInterfaceID300), (LPVOID *)&devIntf);
    (*plug)->Release(plug);
    if (res != S_OK || !devIntf) {
        return false;
    }

    UInt16 vid = 0, pid = 0;
    (*devIntf)->GetDeviceVendor(devIntf, &vid);
    (*devIntf)->GetDeviceProduct(devIntf, &pid);

    char prodName[128];
    copy_string_prop(usbDevice, CFSTR("USB Product Name"), prodName, sizeof(prodName));
    if (prodName[0] == '\0') {
        snprintf(prodName, sizeof(prodName), "USB XInput %04X:%04X", vid, pid);
    }

    // Standard Xbox 360 / XInput USB interface signature: Class 0xFF, SubClass 0x5D, Protocol 0x01
    IOUSBFindInterfaceRequest req;
    req.bInterfaceClass = 0xFF;
    req.bInterfaceSubClass = 0x5D;
    req.bInterfaceProtocol = 0x01;
    req.bAlternateSetting = kIOUSBFindInterfaceDontCare;

    io_iterator_t iiter = 0;
    bool attached = false;
    if ((*devIntf)->CreateInterfaceIterator(devIntf, &req, &iiter) == kIOReturnSuccess && iiter) {
        io_service_t iface;
        while ((iface = IOIteratorNext(iiter))) {
            IOCFPlugInInterface **iplug = NULL;
            SInt32 iscore = 0;
            if (IOCreatePlugInInterfaceForService(iface, kIOUSBInterfaceUserClientTypeID,
                                                  kIOCFPlugInInterfaceID, &iplug, &iscore) == kIOReturnSuccess && iplug) {
                IOUSBInterfaceInterface300 **intf = NULL;
                if ((*iplug)->QueryInterface(iplug, CFUUIDGetUUIDBytes(kIOUSBInterfaceInterfaceID300), (LPVOID *)&intf) == S_OK && intf) {
                    if ((*intf)->USBInterfaceOpen(intf) == kIOReturnSuccess) {
                        UInt8 numEps = 0;
                        (*intf)->GetNumEndpoints(intf, &numEps);
                        UInt8 inPipe = 0, outPipe = 0;
                        UInt16 inMaxPkt = 32;
                        UInt8 inInterval = 4;

                        for (UInt8 p = 1; p <= numEps; p++) {
                            UInt8 dir = 0, num = 0, ttype = 0, interval = 0;
                            UInt16 maxPkt = 0;
                            if ((*intf)->GetPipeProperties(intf, p, &dir, &num, &ttype, &maxPkt, &interval) == kIOReturnSuccess) {
                                if (dir == kUSBIn && inPipe == 0) {
                                    inPipe = p;
                                    inMaxPkt = maxPkt;
                                    inInterval = interval;
                                } else if (dir == kUSBOut && outPipe == 0) {
                                    outPipe = p;
                                }
                            }
                        }

                        if (inPipe != 0) {
                            CFRunLoopSourceRef src = NULL;
                            if ((*intf)->CreateInterfaceAsyncEventSource(intf, &src) == kIOReturnSuccess && src) {
                                CFRunLoopAddSource(h->run_loop, src, kCFRunLoopDefaultMode);

                                // Xbox 360 / 8BitDo / third-party XInput initialization sequence
                                if (outPipe != 0) {
                                    uint8_t init_pkt[3] = {0x01, 0x03, 0x02};
                                    (*intf)->WritePipe(intf, outPipe, init_pkt, sizeof(init_pkt));
                                    uint8_t led_p1[3] = {0x01, 0x03, 0x06};
                                    (*intf)->WritePipe(intf, outPipe, led_p1, sizeof(led_p1));
                                }

                                // Vendor control transfer 0xC1/0x01 (Linux xpad compatibility)
                                uint8_t cbuf[20] = {0};
                                IOUSBDevRequest creq = {0};
                                creq.bmRequestType = 0xC1;
                                creq.bRequest = 0x01;
                                creq.wValue = 0x0100;
                                creq.wIndex = 0x0000;
                                creq.wLength = sizeof(cbuf);
                                creq.pData = cbuf;
                                (*devIntf)->DeviceRequest(devIntf, &creq);

                                io_object_t rem = 0;
                                IOServiceAddInterestNotification(h->notify_port, usbDevice, kIOGeneralInterest,
                                                                 device_removed_cb, h, &rem);

                                pthread_mutex_lock(&h->lock);
                                h->intf = intf;
                                h->async_source = src;
                                h->removal_notify = rem;
                                h->in_pipe = inPipe;
                                h->out_pipe = outPipe;
                                h->in_max_pkt = inMaxPkt > 32 ? 32 : inMaxPkt;
                                h->info.connected = true;
                                h->info.vendor_id = vid;
                                h->info.product_id = pid;
                                h->info.poll_interval_ms = inInterval;
                                strncpy(h->info.product_name, prodName, sizeof(h->info.product_name) - 1);
                                pthread_mutex_unlock(&h->lock);

                                notify_status(h);

                                UInt32 reqSize = h->in_max_pkt > 0 ? h->in_max_pkt : 32;
                                (*intf)->ReadPipeAsync(intf, inPipe, h->read_buf, reqSize, read_complete_cb, h);
                                attached = true;
                            } else {
                                (*intf)->USBInterfaceClose(intf);
                                (*intf)->Release(intf);
                            }
                        } else {
                            (*intf)->USBInterfaceClose(intf);
                            (*intf)->Release(intf);
                        }
                    } else {
                        (*intf)->Release(intf);
                    }
                }
                (*iplug)->Release(iplug);
            }
            IOObjectRelease(iface);
            if (attached) break;
        }
        IOObjectRelease(iiter);
    }

    (*devIntf)->Release(devIntf);
    return attached;
}

static void devices_added_cb(void *refCon, io_iterator_t iterator) {
    USBXInputHandle *h = (USBXInputHandle *)refCon;
    io_service_t dev;
    while ((dev = IOIteratorNext(iterator))) {
        if (h->intf == NULL) {
            try_attach_device(h, dev);
        }
        IOObjectRelease(dev);
    }
}

static void *usb_thread_main(void *arg) {
    USBXInputHandle *h = (USBXInputHandle *)arg;
    pthread_setname_np("dev.mereith.padbridge.usb");
    pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0);

    h->run_loop = CFRunLoopGetCurrent();
    h->notify_port = IONotificationPortCreate(kIOMainPortDefault);
    CFRunLoopSourceRef notifySrc = IONotificationPortGetRunLoopSource(h->notify_port);
    CFRunLoopAddSource(h->run_loop, notifySrc, kCFRunLoopDefaultMode);

    CFMutableDictionaryRef matching = IOServiceMatching(kIOUSBDeviceClassName);
    if (IOServiceAddMatchingNotification(h->notify_port, kIOFirstMatchNotification, matching,
                                         devices_added_cb, h, &h->added_iter) == kIOReturnSuccess) {
        devices_added_cb(h, h->added_iter);
    }

    while (!h->stop_requested) {
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.25, false);
    }

    close_current_interface(h);

    if (h->added_iter) {
        IOObjectRelease(h->added_iter);
        h->added_iter = 0;
    }
    if (h->notify_port) {
        IONotificationPortDestroy(h->notify_port);
        h->notify_port = NULL;
    }
    h->run_loop = NULL;
    return NULL;
}

USBXInputHandle *usb_xinput_create(USBXInputReportCallback report_cb,
                                   USBXInputStatusCallback status_cb,
                                   void *context) {
    USBXInputHandle *h = (USBXInputHandle *)calloc(1, sizeof(USBXInputHandle));
    if (!h) return NULL;
    h->report_cb = report_cb;
    h->status_cb = status_cb;
    h->context = context;
    pthread_mutex_init(&h->lock, NULL);
    return h;
}

void usb_xinput_start(USBXInputHandle *handle) {
    if (!handle || handle->running) return;
    handle->stop_requested = false;
    handle->running = true;
    pthread_create(&handle->thread, NULL, usb_thread_main, handle);
}

void usb_xinput_stop(USBXInputHandle *handle) {
    if (!handle || !handle->running) return;
    handle->stop_requested = true;
    if (handle->run_loop) {
        CFRunLoopStop(handle->run_loop);
    }
    pthread_join(handle->thread, NULL);
    handle->running = false;
}

void usb_xinput_destroy(USBXInputHandle *handle) {
    if (!handle) return;
    usb_xinput_stop(handle);
    pthread_mutex_destroy(&handle->lock);
    free(handle);
}

bool usb_xinput_set_rumble(USBXInputHandle *handle, uint8_t left_motor, uint8_t right_motor) {
    if (!handle) return false;
    pthread_mutex_lock(&handle->lock);
    IOUSBInterfaceInterface300 **intf = handle->intf;
    UInt8 outPipe = handle->out_pipe;
    if (!intf || !outPipe) {
        pthread_mutex_unlock(&handle->lock);
        return false;
    }
    uint8_t pkt[8] = {0x00, 0x08, 0x00, left_motor, right_motor, 0x00, 0x00, 0x00};
    IOReturn kr = (*intf)->WritePipe(intf, outPipe, pkt, sizeof(pkt));
    pthread_mutex_unlock(&handle->lock);
    return kr == kIOReturnSuccess;
}

bool usb_xinput_send_led(USBXInputHandle *handle, uint8_t pattern) {
    if (!handle) return false;
    pthread_mutex_lock(&handle->lock);
    IOUSBInterfaceInterface300 **intf = handle->intf;
    UInt8 outPipe = handle->out_pipe;
    if (!intf || !outPipe) {
        pthread_mutex_unlock(&handle->lock);
        return false;
    }
    uint8_t pkt[3] = {0x01, 0x03, pattern};
    IOReturn kr = (*intf)->WritePipe(intf, outPipe, pkt, sizeof(pkt));
    pthread_mutex_unlock(&handle->lock);
    return kr == kIOReturnSuccess;
}
