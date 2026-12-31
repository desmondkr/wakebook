#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds the menu bar app and installs it to /Applications. Needs no admin password.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product WakebookApp 2>&1 | grep -E "error|complete" || true
work="$(mktemp -d)"
./scripts/build-app.sh .build/release/WakebookApp "$work"
pkill -x WakebookApp || true
rm -rf /Applications/Wakebook.app
mv "$work/Wakebook.app" /Applications/
rm -rf "$work"
open /Applications/Wakebook.app
