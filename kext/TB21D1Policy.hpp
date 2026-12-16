#pragma once
#include <stdint.h>

namespace tb21d1 {
constexpr bool scalarFits(uint64_t value) { return value <= UINT32_MAX; }

constexpr bool allowed(uint32_t method, uint32_t arg, bool writes) {
    switch (method) {
    case 0: // GBMD
    case 7: // thermal zone _TMP
        return arg == 0;
    case 1: // SBMC: enable/disable conservation or rapid charge
        return writes && (arg == 3 || arg == 5 || arg == 7 || arg == 8);
    case 4: // DYTC: query/get, or set MMC 2/3/F. No global reset and no other functions.
        return arg == 0 || arg == 2 ||
            (writes && (arg == 0x12B001 || arg == 0x13B001 || arg == 0x1FB001));
    default:
        return false;
    }
}
constexpr bool chargeReadbackValid(uint32_t value) {
    return (value & 0xff) != 0xff;
}
}
