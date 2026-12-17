// ThinkBookVPC — tiny bridge from user space to the Lenovo VPC2004 ACPI device.
//
// It only evaluates a fixed whitelist of VPC methods with a fixed whitelist of
// arguments, so the user-space app can never call arbitrary ACPI code.
#pragma once

#include <IOKit/IOService.h>
#include <IOKit/IOUserClient.h>
#include <IOKit/IOLib.h>
#include <IOKit/acpi/IOACPIPlatformDevice.h>
#include <IOKit/acpi/IOACPITypes.h>
#include <sys/kauth.h>

// Preserve the upstream user-client selector/method layout. Non-power methods are not exposed.
enum TBVPCMethod : uint32_t {
    kTBMethodGBMD = 0, kTBMethodSBMC = 1, kTBMethodDYTC = 4, kTBMethodCPUTemp = 7,
};
enum TBVPCSelector : uint32_t {
    kTBSelectorEvaluate = 0, kTBSelectorHasMethod = 1,
};

class local_thinkbook21d1_VPC : public IOService {
    OSDeclareDefaultStructors(local_thinkbook21d1_VPC)
public:
    bool start(IOService *provider) override;
    void stop(IOService *provider) override;
    IOReturn evaluate(uint32_t method, uint32_t arg, uint32_t *result);
    bool hasMethod(uint32_t method);
private:
    IOACPIPlatformDevice *vpc = nullptr;
    IOLock *lock = nullptr;
    bool writesEnabled = false;
};

class local_thinkbook21d1_VPCUserClient : public IOUserClient {
    OSDeclareDefaultStructors(local_thinkbook21d1_VPCUserClient)

public:
    bool initWithTask(task_t owningTask, void *securityID, UInt32 type) override;
    bool start(IOService *provider) override;
    IOReturn clientClose() override;
    IOReturn externalMethod(uint32_t selector, IOExternalMethodArguments *args,
                            IOExternalMethodDispatch *dispatch, OSObject *target,
                            void *reference) override;

private:
    local_thinkbook21d1_VPC *owner = nullptr;
    task_t task = nullptr;
};
