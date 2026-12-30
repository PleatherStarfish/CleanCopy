#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
case "${1:-app}" in
  test)
    sed '/^final class Monitor/,$d' CleanCopy.swift > build/test.swift
    cat Tests.swift >> build/test.swift
    swiftc -module-cache-path build/cache build/test.swift -o build/tests
    build/tests
    exit ;;
  app|dmg) ;;
  *) echo 'Usage: bash build.sh [app|test|dmg]' >&2; exit 2 ;;
esac
app="build/Clean Copy.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
for arch in arm64 x86_64; do
    swiftc -target "$arch-apple-macosx13.0" -O -module-cache-path build/cache CleanCopy.swift -o "build/$arch"
done
lipo -create build/arm64 build/x86_64 -output "$app/Contents/MacOS/CleanCopy"
codesign --force -s - "$app"
codesign --verify --strict --all-architectures "$app"
if [[ ${1:-app} == dmg ]]; then
    stage=$(mktemp -d build/stage.XXXXXX)
    ditto "$app" "$stage/Clean Copy.app"
    cp "Start Here.txt" "$stage/"
    ln -s /Applications "$stage/Applications"
    hdiutil create -ov -volname 'Clean Copy' -srcfolder "$stage" -format UDZO -fs HFS+ 'build/Clean Copy.dmg'
    hdiutil verify 'build/Clean Copy.dmg'
fi
