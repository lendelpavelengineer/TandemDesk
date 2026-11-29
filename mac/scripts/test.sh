#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
plugins="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"

if [ -d "$plugins" ]; then
    set -- -Xswiftc -plugin-path -Xswiftc "$plugins" "$@"
fi

swift test -c release -Xswiftc -enable-testing "$@"
