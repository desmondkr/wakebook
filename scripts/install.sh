#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Installs the already built binary (swift build -c release) as a root LaunchDaemon.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Please run this with sudo."; exit 1; }
here="$(cd "$(dirname "$0")/.." && pwd)"
bin="$here/.build/release/wakebook"
[ -x "$bin" ] || { echo "Run 'swift build -c release' first."; exit 1; }
tool=/Library/PrivilegedHelperTools/wakebook
plist=/Library/LaunchDaemons/io.github.desmondkr.wakebook.daemon.plist
data="/Library/Application Support/Wakebook"

launchctl bootout system/io.github.desmondkr.wakebook.daemon 2>/dev/null && sleep 1 || true
install -d -o root -g wheel -m 755 /Library/PrivilegedHelperTools "$data" /usr/local/bin
install -o root -g wheel -m 755 "$bin" "$tool"
install -o root -g wheel -m 644 "$here/scripts/io.github.desmondkr.wakebook.daemon.plist" "$plist"
[ -e "$data/config.json" ] || install -o root -g wheel -m 644 "$here/scripts/config.default.json" "$data/config.json"
install -o root -g wheel -m 755 "$here/scripts/uninstall.sh" "$data/uninstall.sh"
ln -sfn "$tool" /usr/local/bin/wakebook

# Let the installing user change settings without a password. Not included: daemon, release.
user="${SUDO_USER:-}"
if [[ "$user" =~ ^[A-Za-z0-9_-]+$ ]] && [ "$user" != root ]; then
    rule="$(mktemp)"
    echo "$user ALL=(root) NOPASSWD: $tool hold *, $tool cycle *, $tool charge-off, $tool full, $tool heat *, $tool battery *, $tool display on, $tool display off, $tool wifi on, $tool wifi off, $tool awake on, $tool awake open, $tool defaults, $tool awake off" > "$rule"
    /usr/sbin/visudo -cqf "$rule"
    install -o root -g wheel -m 440 "$rule" /etc/sudoers.d/wakebook
    rm -f "$rule"
fi

launchctl enable system/io.github.desmondkr.wakebook.daemon
launchctl bootstrap system "$plist"
sleep 3
"$tool" status
