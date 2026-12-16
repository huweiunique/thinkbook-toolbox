"""Check the ACPI contract against checksum-verified stock J6CN50WW tables, not a fixture."""
import hashlib
import sys
from pathlib import Path

root = Path(sys.argv[1])
wanted = {
    "DSDT": "d7fce7c20733e6c5ffa73548eeb4ca3761d5776cc4d98c2e15e407c4018aefe0",
    "THERMAL0": "e05054dde80f6f38918c7c34090077a44dbb5fdb2eb32442ce5c9f98c92e7162",
    "MPMS": "9515eb070bee863399559373cbf1808cb21b80c937dcccb66860d7f948eb9f57",
}
dsl = {}
for f in root.glob("*.aml"):
    data = f.read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    for name, expected in wanted.items():
        if digest == expected:
            assert sum(data) % 256 == 0 and int.from_bytes(data[4:8], "little") == len(data), f
            dsl[name] = f.with_suffix(".dsl").read_text()
assert set(dsl) == set(wanted), f"wrong/missing firmware tables: {set(wanted) - set(dsl)}"
d, t, m = (dsl[x] for x in wanted)
for fragment in ('"VPC2004"', 'Name (_VPC, 0xFE0D0014)', 'Return (_VPC)', 'Method (GBMD, 0,',
                 'Method (SBMC, 1,', 'RDER (0x02B4)', 'Method (DYTC, 1,', 'Case (0x0B)',
                 'ECCC (0x30, 0xA0, Zero, Zero)', 'ECCC (0x30, 0xA1, Zero, Zero)',
                 'ECCC (0x31, 0xA0, Zero, Zero)', 'ECCC (0x31, 0xA1, Zero, Zero)',
                 'ECCC (0x60, 0xA0, Zero, Zero)', 'ECCC (0x60, 0xA4, Zero, Zero)',
                 'ECCC (0x60, 0xA2, Zero, Zero)', 'SMMC = Local3'):
    assert fragment in d, fragment
for fragment in ('ThermalZone (TZ01)', 'Method (_TMP, 0,', '.TCPU', '0x0B74', '0x0AAC'):
    assert fragment in t, fragment
for fragment in ('Chassis Fan information', 'SENS [0x24] = Local2', 'M012 (0xFED80400'):
    assert fragment in m, fragment
print("PASS: stock DSDT/THERMAL0/MPMS identities, checksums and 21D1 ACPI contract.")
