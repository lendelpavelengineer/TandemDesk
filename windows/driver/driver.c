#include <windows.h>
#include <wdf.h>
#include <vhf.h>
#include <initguid.h>

#define IOCTL_TANDEMPAD_SUBMIT CTL_CODE(FILE_DEVICE_UNKNOWN, 0x800, METHOD_BUFFERED, FILE_WRITE_ACCESS)
#define REPORT_SIZE 17
#define REPORT_ID 1

DEFINE_GUID(GUID_DEVINTERFACE_TANDEMPAD, 0x4f0d2a7e, 0x6c1b, 0x4b8e, 0x9f, 0x3a, 0x2d, 0x5c, 0x8a, 0x17, 0xb6, 0xe4);

// Report descriptor
static UCHAR ReportDescriptor[] = {
    0x05, 0x01, 0x09, 0x05, 0xA1, 0x01, 0x85, 0x01,
    0x09, 0x01, 0xA1, 0x00, 0x09, 0x30, 0x09, 0x31, 0x15, 0x00, 0x27, 0xFF, 0xFF, 0x00, 0x00,
    0x95, 0x02, 0x75, 0x10, 0x81, 0x02, 0xC0,
    0x09, 0x01, 0xA1, 0x00, 0x09, 0x32, 0x09, 0x35, 0x15, 0x00, 0x27, 0xFF, 0xFF, 0x00, 0x00,
    0x95, 0x02, 0x75, 0x10, 0x81, 0x02, 0xC0,
    0x05, 0x02, 0x09, 0xC5, 0x15, 0x00, 0x26, 0xFF, 0x03, 0x95, 0x01, 0x75, 0x0A, 0x81, 0x02,
    0x15, 0x00, 0x25, 0x00, 0x75, 0x06, 0x95, 0x01, 0x81, 0x03,
    0x05, 0x02, 0x09, 0xC4, 0x15, 0x00, 0x26, 0xFF, 0x03, 0x95, 0x01, 0x75, 0x0A, 0x81, 0x02,
    0x15, 0x00, 0x25, 0x00, 0x75, 0x06, 0x95, 0x01, 0x81, 0x03,
    0x05, 0x01, 0x09, 0x39, 0x15, 0x01, 0x25, 0x08, 0x35, 0x00, 0x46, 0x3B, 0x01, 0x66, 0x14, 0x00,
    0x75, 0x04, 0x95, 0x01, 0x81, 0x42,
    0x75, 0x04, 0x95, 0x01, 0x15, 0x00, 0x25, 0x00, 0x35, 0x00, 0x45, 0x00, 0x65, 0x00, 0x81, 0x03,
    0x05, 0x09, 0x19, 0x01, 0x29, 0x0F, 0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, 0x0F, 0x81, 0x02,
    0x15, 0x00, 0x25, 0x00, 0x75, 0x01, 0x95, 0x01, 0x81, 0x03,
    0x05, 0x0C, 0x0A, 0xB2, 0x00, 0x15, 0x00, 0x25, 0x01, 0x95, 0x01, 0x75, 0x01, 0x81, 0x02,
    0x15, 0x00, 0x25, 0x00, 0x75, 0x07, 0x95, 0x01, 0x81, 0x03,
    0x05, 0x0F, 0x09, 0x21, 0x85, 0x03, 0xA1, 0x02,
    0x09, 0x97, 0x15, 0x00, 0x25, 0x01, 0x75, 0x04, 0x95, 0x01, 0x91, 0x02,
    0x15, 0x00, 0x25, 0x00, 0x75, 0x04, 0x95, 0x01, 0x91, 0x03,
    0x09, 0x70, 0x15, 0x00, 0x25, 0x64, 0x75, 0x08, 0x95, 0x04, 0x91, 0x02,
    0x09, 0x50, 0x66, 0x01, 0x10, 0x55, 0x0E, 0x15, 0x00, 0x26, 0xFF, 0x00, 0x75, 0x08, 0x95, 0x01, 0x91, 0x02,
    0x09, 0xA7, 0x15, 0x00, 0x26, 0xFF, 0x00, 0x75, 0x08, 0x95, 0x01, 0x91, 0x02,
    0x65, 0x00, 0x55, 0x00, 0x09, 0x7C, 0x15, 0x00, 0x26, 0xFF, 0x00, 0x75, 0x08, 0x95, 0x01, 0x91, 0x02,
    0xC0, 0xC0
};

static WCHAR HardwareIds[] = L"HID\\VID_045E&PID_0B12&IG_00\0HID\\VID_045E&PID_02FF&IG_00\0";

// Device context
typedef struct _DEVICE_CONTEXT {
    WDFIOTARGET Target;
    WDFWAITLOCK Lock;
    VHFHANDLE Pad;
    WDFFILEOBJECT Owner;
    BOOLEAN IsTargetOpen;
} DEVICE_CONTEXT;

WDF_DECLARE_CONTEXT_TYPE_WITH_NAME(DEVICE_CONTEXT, GetContext)

DRIVER_INITIALIZE DriverEntry;
EVT_WDF_DRIVER_DEVICE_ADD EvtDeviceAdd;
EVT_WDF_DEVICE_D0_EXIT EvtD0Exit;
EVT_WDF_FILE_CLEANUP EvtFileCleanup;
EVT_WDF_IO_QUEUE_IO_DEVICE_CONTROL EvtDeviceControl;

// Local target
static void CloseTarget(DEVICE_CONTEXT* context)
{
    if (context->IsTargetOpen) {
        WdfIoTargetClose(context->Target);
        context->IsTargetOpen = FALSE;
    }
}

// Virtual pad
static NTSTATUS CreatePad(DEVICE_CONTEXT* context)
{
    WDF_IO_TARGET_OPEN_PARAMS openParams;
    VHF_CONFIG config;
    VHFHANDLE pad = NULL;
    NTSTATUS status;

    if (!context->IsTargetOpen) {
        WDF_IO_TARGET_OPEN_PARAMS_INIT_OPEN_BY_FILE(&openParams, NULL);
        status = WdfIoTargetOpen(context->Target, &openParams);
        if (!NT_SUCCESS(status)) {
            return status;
        }
        context->IsTargetOpen = TRUE;
    }

    VHF_CONFIG_INIT(&config, WdfIoTargetWdmGetTargetFileHandle(context->Target),
                    (USHORT)sizeof(ReportDescriptor), ReportDescriptor);
    config.VendorID = 0x045E;
    config.ProductID = 0x0B12;
    config.VersionNumber = 0x0509;
    config.HardwareIDs = HardwareIds;
    config.HardwareIDsLength = (USHORT)sizeof(HardwareIds);

    status = VhfCreate(&config, &pad);
    if (!NT_SUCCESS(status)) {
        CloseTarget(context);
        return status;
    }
    status = VhfStart(pad);
    if (!NT_SUCCESS(status)) {
        VhfDelete(pad, TRUE);
        CloseTarget(context);
        return status;
    }
    context->Pad = pad;
    return STATUS_SUCCESS;
}

static void DeletePad(DEVICE_CONTEXT* context)
{
    if (context->Pad != NULL) {
        VhfDelete(context->Pad, TRUE);
        context->Pad = NULL;
    }
    CloseTarget(context);
    context->Owner = NULL;
}

static NTSTATUS SubmitReport(DEVICE_CONTEXT* context, WDFFILEOBJECT file, PUCHAR report)
{
    HID_XFER_PACKET packet;
    NTSTATUS status;

    if (context->Owner != NULL && context->Owner != file) {
        return STATUS_DEVICE_BUSY;
    }
    if (context->Pad == NULL) {
        status = CreatePad(context);
        if (!NT_SUCCESS(status)) {
            return status;
        }
    }
    context->Owner = file;
    packet.reportBuffer = report;
    packet.reportBufferLen = REPORT_SIZE;
    packet.reportId = REPORT_ID;
    return VhfReadReportSubmit(context->Pad, &packet);
}

// Requests
void EvtDeviceControl(WDFQUEUE queue, WDFREQUEST request, size_t outputLength, size_t inputLength, ULONG code)
{
    DEVICE_CONTEXT* context = GetContext(WdfIoQueueGetDevice(queue));
    PVOID input = NULL;
    size_t length = 0;
    NTSTATUS status;

    UNREFERENCED_PARAMETER(outputLength);
    UNREFERENCED_PARAMETER(inputLength);
    if (code != IOCTL_TANDEMPAD_SUBMIT) {
        WdfRequestComplete(request, STATUS_INVALID_DEVICE_REQUEST);
        return;
    }
    status = WdfRequestRetrieveInputBuffer(request, REPORT_SIZE, &input, &length);
    if (NT_SUCCESS(status) && (length != REPORT_SIZE || *(PUCHAR)input != REPORT_ID)) {
        status = STATUS_INVALID_PARAMETER;
    }
    if (NT_SUCCESS(status)) {
        WdfWaitLockAcquire(context->Lock, NULL);
        status = SubmitReport(context, WdfRequestGetFileObject(request), (PUCHAR)input);
        WdfWaitLockRelease(context->Lock);
    }
    WdfRequestComplete(request, status);
}

void EvtFileCleanup(WDFFILEOBJECT file)
{
    DEVICE_CONTEXT* context = GetContext(WdfFileObjectGetDevice(file));

    WdfWaitLockAcquire(context->Lock, NULL);
    if (context->Owner == file) {
        DeletePad(context);
    }
    WdfWaitLockRelease(context->Lock);
}

// Power
NTSTATUS EvtD0Exit(WDFDEVICE device, WDF_POWER_DEVICE_STATE targetState)
{
    DEVICE_CONTEXT* context = GetContext(device);

    UNREFERENCED_PARAMETER(targetState);
    WdfWaitLockAcquire(context->Lock, NULL);
    DeletePad(context);
    WdfWaitLockRelease(context->Lock);
    return STATUS_SUCCESS;
}

// Device setup
NTSTATUS EvtDeviceAdd(WDFDRIVER driver, PWDFDEVICE_INIT deviceInit)
{
    WDF_PNPPOWER_EVENT_CALLBACKS power;
    WDF_FILEOBJECT_CONFIG files;
    WDF_OBJECT_ATTRIBUTES attributes;
    WDF_IO_QUEUE_CONFIG queue;
    DEVICE_CONTEXT* context;
    WDFDEVICE device;
    NTSTATUS status;

    UNREFERENCED_PARAMETER(driver);
    WDF_PNPPOWER_EVENT_CALLBACKS_INIT(&power);
    power.EvtDeviceD0Exit = EvtD0Exit;
    WdfDeviceInitSetPnpPowerEventCallbacks(deviceInit, &power);

    WDF_FILEOBJECT_CONFIG_INIT(&files, WDF_NO_EVENT_CALLBACK, WDF_NO_EVENT_CALLBACK, EvtFileCleanup);
    WdfDeviceInitSetFileObjectConfig(deviceInit, &files, WDF_NO_OBJECT_ATTRIBUTES);

    WDF_OBJECT_ATTRIBUTES_INIT_CONTEXT_TYPE(&attributes, DEVICE_CONTEXT);
    status = WdfDeviceCreate(&deviceInit, &attributes, &device);
    if (!NT_SUCCESS(status)) {
        return status;
    }
    context = GetContext(device);

    WDF_OBJECT_ATTRIBUTES_INIT(&attributes);
    attributes.ParentObject = device;
    status = WdfIoTargetCreate(device, &attributes, &context->Target);
    if (!NT_SUCCESS(status)) {
        return status;
    }
    status = WdfWaitLockCreate(&attributes, &context->Lock);
    if (!NT_SUCCESS(status)) {
        return status;
    }

    WDF_IO_QUEUE_CONFIG_INIT_DEFAULT_QUEUE(&queue, WdfIoQueueDispatchSequential);
    queue.EvtIoDeviceControl = EvtDeviceControl;
    status = WdfIoQueueCreate(device, &queue, WDF_NO_OBJECT_ATTRIBUTES, WDF_NO_HANDLE);
    if (!NT_SUCCESS(status)) {
        return status;
    }
    return WdfDeviceCreateDeviceInterface(device, &GUID_DEVINTERFACE_TANDEMPAD, NULL);
}

// Driver entry
NTSTATUS DriverEntry(PDRIVER_OBJECT driverObject, PUNICODE_STRING registryPath)
{
    WDF_DRIVER_CONFIG config;

    WDF_DRIVER_CONFIG_INIT(&config, EvtDeviceAdd);
    return WdfDriverCreate(driverObject, registryPath, WDF_NO_OBJECT_ATTRIBUTES, &config, WDF_NO_HANDLE);
}
