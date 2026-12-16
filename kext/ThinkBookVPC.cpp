#include "ThinkBookVPC.hpp"
#include "TB21D1Policy.hpp"
#include <pexpert/pexpert.h>

#define LOG(fmt, ...) IOLog("ThinkBookVPC: " fmt "\n", ##__VA_ARGS__)

namespace {
constexpr const char *kThermalPath = "\\_TZ.TZ01._TMP";
const char *methodName(uint32_t m) {
    switch (m) {
    case kTBMethodGBMD: return "GBMD";
    case kTBMethodSBMC: return "SBMC";
    case kTBMethodDYTC: return "DYTC";
    case kTBMethodCPUTemp: return kThermalPath;
    default: return nullptr;
    }
}
}

OSDefineMetaClassAndStructors(local_thinkbook21d1_VPC, IOService)

bool local_thinkbook21d1_VPC::start(IOService *provider) {
    int enabled = 0;
    if (!PE_parse_boot_argn("tb21d1", &enabled, sizeof(enabled)) || enabled != 1) return false;
    auto *device = OSDynamicCast(IOACPIPlatformDevice, provider);
    UInt32 cfg = 0;
    if (!device || device->validateObject("GBMD") != kIOReturnSuccess ||
        device->validateObject("SBMC") != kIOReturnSuccess ||
        device->validateObject("DYTC") != kIOReturnSuccess ||
        device->evaluateInteger("_CFG", &cfg) != kIOReturnSuccess || cfg != 0xFE0D0014U)
        return false;
    if (!IOService::start(provider)) return false;
    lock = IOLockAlloc();
    if (!lock) return false;
    device->retain();
    vpc = device;
    int writable = 0;
    writesEnabled = PE_parse_boot_argn("tb21d1w", &writable, sizeof(writable)) && writable == 1;
    setProperty("TB21D1WritesEnabled", writesEnabled);
    setProperty("IOUserClientClass", "local_thinkbook21d1_VPCUserClient");
    registerService();
    LOG("21D1 candidate started (%s)", writesEnabled ? "firmware controls opt-in" : "diagnostic mode");
    return true;
}

void local_thinkbook21d1_VPC::stop(IOService *provider) {
    OSSafeReleaseNULL(vpc);
    if (lock) { IOLockFree(lock); lock = nullptr; }
    IOService::stop(provider);
}

bool local_thinkbook21d1_VPC::hasMethod(uint32_t method) {
    const char *name = methodName(method);
    return vpc && name && vpc->validateObject(name) == kIOReturnSuccess;
}

IOReturn local_thinkbook21d1_VPC::evaluate(uint32_t method, uint32_t arg, uint32_t *result) {
    if (!result || !tb21d1::allowed(method, arg, writesEnabled)) return kIOReturnBadArgument;
    if (!hasMethod(method)) return kIOReturnUnsupported;
    const char *name = methodName(method);
    const bool takesArg = method == kTBMethodSBMC || method == kTBMethodDYTC;
    OSNumber *num = takesArg ? OSNumber::withNumber(arg, 32) : nullptr;
    if (takesArg && !num) return kIOReturnNoMemory;

    IOLockLock(lock);
    IOReturn ret;
    UInt32 value = 0;
    if (num) {
        OSObject *params[] = {num};
        ret = vpc->evaluateInteger(name, &value, params, 1);
    } else {
        ret = vpc->evaluateInteger(name, &value);
    }
    IOLockUnlock(lock);

    if (num) num->release();
    if (ret != kIOReturnSuccess) return ret;
    if (method == kTBMethodGBMD && !tb21d1::chargeReadbackValid(value)) return kIOReturnNotReady;
    if (method == kTBMethodDYTC && (value & 0xFF) != 1U) return kIOReturnIOError;
    *result = value;
    return kIOReturnSuccess;
}

OSDefineMetaClassAndStructors(local_thinkbook21d1_VPCUserClient, IOUserClient)

// kIOClientPrivilegeAdministrator only passes for root, so the menu-bar app (running as the
// logged-in user) would always be refused. Accept root, or a member of the "admin" group (gid 80).
// initWithTask runs in the opening process's context, so kauth_cred_get() is the caller's credential.
static bool callerIsAdmin(task_t owningTask) {
    if (IOUserClient::clientHasPrivilege(owningTask, kIOClientPrivilegeAdministrator) == kIOReturnSuccess)
        return true;
    kauth_cred_t cred = kauth_cred_get();
    if (!cred) return false;
    int member = 0;
    return kauth_cred_ismember_gid(cred, 80 /* admin */, &member) == 0 && member;
}

bool local_thinkbook21d1_VPCUserClient::initWithTask(task_t owningTask, void *securityID, UInt32 type) {
    if (!IOUserClient::initWithTask(owningTask, securityID, type)) return false;
    // Only admin users may talk to the firmware.
    if (!callerIsAdmin(owningTask)) {
        LOG("refused non-admin client");
        return false;
    }
    task = owningTask;
    return true;
}

bool local_thinkbook21d1_VPCUserClient::start(IOService *provider) {
    owner = OSDynamicCast(local_thinkbook21d1_VPC, provider);
    if (!owner) return false;
    return IOUserClient::start(provider);
}

IOReturn local_thinkbook21d1_VPCUserClient::clientClose() {
    if (!isInactive()) terminate();
    return kIOReturnSuccess;
}

IOReturn local_thinkbook21d1_VPCUserClient::externalMethod(uint32_t selector, IOExternalMethodArguments *args,
                                                       IOExternalMethodDispatch *, OSObject *, void *) {
    if (!owner || !args) return kIOReturnNotAttached;

    switch (selector) {
    case kTBSelectorEvaluate: {
        if (args->scalarInputCount != 2 || args->scalarOutputCount != 1 ||
            !tb21d1::scalarFits(args->scalarInput[0]) || !tb21d1::scalarFits(args->scalarInput[1]))
            return kIOReturnBadArgument;
        uint32_t result = 0;
        IOReturn r = owner->evaluate((uint32_t)args->scalarInput[0], (uint32_t)args->scalarInput[1], &result);
        if (r == kIOReturnSuccess) args->scalarOutput[0] = result;
        return r;
    }
    case kTBSelectorHasMethod: {
        if (args->scalarInputCount != 1 || args->scalarOutputCount != 1 ||
            !tb21d1::scalarFits(args->scalarInput[0])) return kIOReturnBadArgument;
        args->scalarOutput[0] = owner->hasMethod((uint32_t)args->scalarInput[0]) ? 1 : 0;
        return kIOReturnSuccess;
    }
    default:
        return kIOReturnUnsupported;
    }
}
