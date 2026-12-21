#!/bin/sh
set -eu
cd "$(dirname "$0")"
app=.build/PlusMeter.app
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
swiftc PlusMeter.swift -o "$app/Contents/MacOS/PlusMeter"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
"$app/Contents/MacOS/PlusMeter" --test
