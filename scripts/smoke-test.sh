#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Installs Wakebook for real, checks it and removes it again. Meant for throwaway CI machines.
# Tests the source build, or the installer package if one is given: smoke-test.sh dist/Wakebook-0.2.1.pkg
set -uo pipefail
[ "${CI:-}" = true ] || { echo "This changes system settings and removes Wakebook. It only runs in CI."; exit 1; }
cd "$(dirname "$0")/.."
failed=0
pkg="${1:-}"
check() { # check NAME COMMAND...
    local name="$1"; shift
    if "$@" >/dev/null 2>&1; then echo "ok    $name"; else echo "FAIL  $name"; failed=1; fi
}
switch() { ioreg -r -d 1 -c IOPMrootDomain | grep -q "\"SleepDisabled\" = $1"; }
within() { # within SECONDS COMMAND...
    local end=$((SECONDS + $1)); shift
    until "$@"; do [ $SECONDS -lt $end ] || return 1; sleep 0.5; done
}
status() { wakebook status | grep -qE "$1"; }
app() { pgrep -x WakebookApp >/dev/null; }

sw_vers -productVersion; uname -m; sysctl -n hw.model
ioreg -r -d 1 -c IOPMrootDomain | grep -E "SleepDisabled|Clamshell" || echo "sleep switch not listed before the installation"

if [ -n "$pkg" ]; then
    sudo installer -pkg "$pkg" -target / || { cat /var/log/install.log | tail -40; exit 1; }
    check "runs on Apple silicon and Intel" bash -c 'for f in /Library/PrivilegedHelperTools/wakebook /Applications/Wakebook.app/Contents/MacOS/WakebookApp; do for a in arm64 x86_64; do lipo "$f" -verify_arch $a || exit 1; done; done'
    check "app signature is intact" codesign --verify --deep --strict /Applications/Wakebook.app
else
    sudo ./scripts/install.sh
fi
check "service runs" within 20 status "Service running: +yes"
check "sleep is blocked" within 10 switch Yes
sudo pmset -a disablesleep 0
check "foreign change is corrected" within 6 switch Yes
check "correction is recorded" within 20 status "Sleep corrections: [1-9]"
sudo -k
check "lid open mode without password" /usr/local/bin/wakebook awake open
check "closing the lid would allow sleep" within 10 switch No
check "idle sleep is still prevented" within 10 bash -c 'pmset -g assertions | grep PreventUserIdleSystemSleep | grep -q Wakebook'
check "awake off without password" /usr/local/bin/wakebook awake off
check "sleep is allowed again" within 10 switch No
check "awake on without password" /usr/local/bin/wakebook awake on
check "sleep is blocked again" within 10 switch Yes
check "battery limits without password" /usr/local/bin/wakebook battery 45 30
check "unsafe value is refused" bash -c '! /usr/local/bin/wakebook battery 45 2'
check "display and Wi-Fi settings without password" bash -c '/usr/local/bin/wakebook display on && /usr/local/bin/wakebook wifi off'
check "settings are saved" bash -c 'wakebook diagnose | grep -q "display on true.*45 min / 30%, Wi-Fi recovery false"'
check "defaults come back" bash -c '/usr/local/bin/wakebook defaults && wakebook diagnose | grep -q "display on false.*30 min / 20%, Wi-Fi recovery true"'
check "diagnostics contain no user or host name" bash -c '! wakebook diagnose | grep -qiE "$(id -un)|$(hostname -s)"'
sudo pkill -9 -x wakebook
check "service restarts after a crash" within 30 pgrep -x wakebook
check "no charge error" bash -c '! wakebook status | grep -q "Charge error"'
[ -n "$pkg" ] || ./scripts/install-app.sh
check "app starts" within 15 app
[ -n "$pkg" ] || check "app uses the current look" bash -c 'otool -l /Applications/Wakebook.app/Contents/MacOS/WakebookApp | grep -q "sdk $(xcrun --show-sdk-version)"'
sleep 10
check "app keeps running" app
wakebook status; wakebook check; wakebook report
cat /Library/Logs/wakebook.log

sudo "/Library/Application Support/Wakebook/uninstall.sh"
check "installer receipt is gone" bash -c '! pkgutil --pkg-info io.github.desmondkr.wakebook.pkg'
check "sleep follows macOS after removal" within 10 switch No
check "service is gone" bash -c '! pgrep -x wakebook'
for f in /usr/local/bin/wakebook /Library/PrivilegedHelperTools/wakebook /etc/sudoers.d/wakebook /Applications/Wakebook.app "/Library/Application Support/Wakebook" /Library/Logs/wakebook.log; do
    check "removed: $f" test ! -e "$f"
done
exit $failed
