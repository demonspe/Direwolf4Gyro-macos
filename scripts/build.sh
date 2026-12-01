#!/bin/bash
set -euo pipefail

source_dir="${1:-${KARABINER_SOURCE_DIR:-}}"
if [[ $# -gt 1 || ! -d "$source_dir/include/pqrs/karabiner/driverkit" || ! -d "$source_dir/vendor/vendor/include" ]]; then
    printf 'Usage: %s /path/to/Karabiner-DriverKit-VirtualHIDDevice-8.9.0\n' "$0" >&2
    exit 2
fi
source_dir="$(cd "$source_dir" && pwd -P)"
headers="$source_dir/vendor/vendor/include"
cd "$(dirname "$0")/.."

scratch="$(mktemp -d "${TMPDIR:-/tmp}/direwolf-build.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
bundle="$scratch/Direwolf 4 Gyro Mouse.app"
executables="$bundle/Contents/MacOS"
mkdir -p "$executables" "$bundle/Contents/Resources" build/module-cache
cp Resources/Info.plist "$bundle/Contents/Info.plist"
cp Resources/AppIcon.icns "$bundle/Contents/Resources/"

export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-14.0}"
swift_flags=(-O -target "$(uname -m)-apple-macosx$MACOSX_DEPLOYMENT_TARGET" -module-cache-path build/module-cache)
shared_sources=(Sources/Controller/*.swift Sources/Gyro/*.swift)

clang -I"$headers" -c "$source_dir/vendor/vendor/src/pqrs/osx/autorelease_pool/PQRSOSXAutoreleasePoolImpl.m" \
    -o "$scratch/pool.o"
clang++ -std=c++23 -O2 -I"$source_dir/include" -I"$headers" Sources/KarabinerBridge/main.cpp "$scratch/pool.o" \
    -framework Foundation -o "$executables/direwolf-hid-bridge"
swiftc "${swift_flags[@]}" "${shared_sources[@]}" Sources/App/*.swift -o "$executables/DirewolfGyro"
swiftc "${swift_flags[@]}" "${shared_sources[@]}" Sources/Probe/main.swift -o build/direwolf-probe

codesign --force --sign - "$executables/direwolf-hid-bridge"
codesign --force --sign - "$bundle"
codesign --verify --deep --strict "$bundle"
ditto "$bundle" 'build/Direwolf 4 Gyro Mouse.app'
codesign --verify --deep --strict 'build/Direwolf 4 Gyro Mouse.app'
printf 'Built %s/build/Direwolf 4 Gyro Mouse.app\n' "$PWD"
