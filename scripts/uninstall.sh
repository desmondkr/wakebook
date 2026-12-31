#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Stops the daemon and returns sleep and charging to macOS defaults.
set -uo pipefail
[ "$(id -u)" = 0 ] || { echo "Please run this with sudo."; exit 1; }
tool=/Library/PrivilegedHelperTools/wakebook
launchctl bootout system/io.github.desmondkr.wakebook.daemon 2>/dev/null
sleep 1
[ -x "$tool" ] && "$tool" release
/usr/bin/pmset -a disablesleep 0
rm -f /Library/LaunchDaemons/io.github.desmondkr.wakebook.daemon.plist /usr/local/bin/wakebook /etc/sudoers.d/wakebook "$tool"
rm -f "/Library/Application Support/Wakebook/config.json" "/Library/Application Support/Wakebook/state.json" "/Library/Application Support/Wakebook/history.jsonl" "/Library/Application Support/Wakebook/wifi-off" "/Library/Application Support/Wakebook/uninstall.sh"
rmdir "/Library/Application Support/Wakebook" 2>/dev/null
rm -f /Library/Logs/wakebook.log
pkgutil --forget io.github.desmondkr.wakebook.pkg >/dev/null 2>&1
pkill -x WakebookApp
rm -rf /Applications/Wakebook.app
echo "Wakebook removed. Sleep and charging follow the macOS defaults again."
