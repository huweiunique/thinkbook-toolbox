#include "../kext/TB21D1Policy.hpp"
#include <cassert>
#include <initializer_list>

int main() {
    using namespace tb21d1;
    assert(allowed(0, 0, false) && !allowed(0, 1, false));
    assert(allowed(4, 0, false) && allowed(4, 2, false));
    assert(allowed(7, 0, false)); // CPU thermal zone
    for (unsigned arg : {3u, 5u, 7u, 8u}) {
        assert(!allowed(1, arg, false));
        assert(allowed(1, arg, true));
    }
    assert(!allowed(1, 0, true) && !allowed(1, 0xffffffff, true));
    assert(!allowed(4, 0x1ff, false) && !allowed(4, 0x1ff, true));
    for (unsigned arg : {0x12b001u, 0x13b001u, 0x1fb001u}) {
        assert(!allowed(4, arg, false));
        assert(allowed(4, arg, true));
    }
    for (unsigned arg : {0x1ffb001u, 0x103b001u, 0x002b001u, 0x0f1001u, 0x12b003u})
        assert(!allowed(4, arg, true));
    for (unsigned method : {2u, 3u, 5u, 6u, 8u, 0xffffffffu})
        assert(!allowed(method, 0, true));
    assert(!allowed(7, 1, true));
    assert(chargeReadbackValid(0x20) && !chargeReadbackValid(0x1234ff));
    assert(scalarFits(0xffffffffULL) && !scalarFits(0x100000000ULL));
}
