#!/bin/sh
# Builds and runs the tests in a temporary folder. The installed app and your Claude settings are left alone.
# The pictures the tests draw end up in build/images.
set -e
cd "$(dirname "$0")/.."
T="$(cd "$(mktemp -d -t tierchen)" && pwd -P)"
trap 'rm -rf "$T"' EXIT
mkdir -p build/images
swiftc -swift-version 5 -D TIERCHEN_TEST -o "$T/tests" $(ls Sources/*.swift | grep -v main.swift) Tests/Tests.swift -framework Cocoa
clang -DTIERCHEN_TEST -DPEER='"tests"' -Wall -Wextra -Werror -o "$T/hook" Hook/tierchen-hook.c
clang -DTIERCHEN_TEST -Wall -Wextra -Werror -o "$T/hook-stranger" Hook/tierchen-hook.c
TIERCHEN_DIR="$T/app" "$T/tests" "$T/hook" build/images "$T/hook-stranger"
