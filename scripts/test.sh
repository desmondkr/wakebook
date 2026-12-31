#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Runs the tests. With the command line tools only, the package manager does not always
# find Apple's own test macros, so their path is passed explicitly.
set -euo pipefail
cd "$(dirname "$0")/.."
plugins="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"
if [ -d "$plugins" ]; then
    swift test -Xswiftc -plugin-path -Xswiftc "$plugins" "$@"
else
    swift test "$@"
fi
