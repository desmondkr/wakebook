#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Runs in the installer package as root: sets up the service for the user at the screen and opens the app.
set -euo pipefail
user="$(stat -f %Su /dev/console)"
SUDO_USER="$user" "$(dirname "$0")/wakebook/scripts/install.sh"
if [ "$user" != root ]; then
    # Same owner as after a source build, so install-app.sh can replace the app later.
    chown -R "$user" /Applications/Wakebook.app
    launchctl asuser "$(id -u "$user")" sudo -u "$user" open /Applications/Wakebook.app || true
fi
