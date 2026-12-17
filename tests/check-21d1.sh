#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
"${CXX:-c++}" -std=c++17 -Wall -Wextra -Werror tests/power-policy.cpp -o "$tmp/power-policy"
"$tmp/power-policy"
python3 - <<'PY'
import plistlib
import re
from pathlib import Path
p = plistlib.loads(Path('kext/Info.plist').read_bytes())
assert p['CFBundleIdentifier'] == 'local.thinkbook.TB21D1VPC'
assert list(p['IOKitPersonalities']) == ['ThinkBookVPC']
assert p['IOKitPersonalities']['ThinkBookVPC']['IONameMatch'] == 'VPC2004'
assert 'local_thinkbook21d1_VPC' in Path('app/Sources/ThinkBookKit/VPC.swift').read_text()
snapshot = Path('app/Sources/ThinkBookKit/WidgetSnapshot.swift').read_text()
match = re.search(r'\.appendingPathComponent\("([^"]+/widget\.json)"\)', snapshot)
assert match, 'Could not locate the widget snapshot path in Swift'
entitlements = plistlib.loads(Path('app/Widget/ThinkBookWidget.entitlements').read_bytes())
read_only = 'com.apple.security.temporary-exception.files.home-relative-path.read-only'
assert entitlements == {
    'com.apple.security.app-sandbox': True,
    read_only: ['/' + match[1]],
}, 'The sandboxed widget must have read-only access to exactly the app snapshot'
PY
bash -n build.sh
printf '%s\n' 'PASS: power-policy behavior, IOKit manifest, widget sandbox, build script syntax.'
