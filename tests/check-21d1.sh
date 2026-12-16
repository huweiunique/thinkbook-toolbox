#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
"${CXX:-c++}" -std=c++17 -Wall -Wextra -Werror tests/power-policy.cpp -o "$tmp/power-policy"
"$tmp/power-policy"
python3 - <<'PY'
import plistlib
from pathlib import Path
p = plistlib.loads(Path('kext/Info.plist').read_bytes())
assert p['CFBundleIdentifier'] == 'local.thinkbook.TB21D1VPC'
assert list(p['IOKitPersonalities']) == ['ThinkBookVPC']
assert p['IOKitPersonalities']['ThinkBookVPC']['IONameMatch'] == 'VPC2004'
assert 'local_thinkbook21d1_VPC' in Path('app/Sources/ThinkBookKit/VPC.swift').read_text()
PY
bash -n build.sh
printf '%s\n' 'PASS: power-policy behavior, IOKit manifest, build script syntax.'
