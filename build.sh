#!/bin/sh
set -eu
cd "$(dirname "$0")"
app=.build/PlusMeter.app
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
export MACOSX_DEPLOYMENT_TARGET=13.0
swiftc PlusMeter.swift -o "$app/Contents/MacOS/PlusMeter"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
"$app/Contents/MacOS/PlusMeter" --test
"$app/Contents/MacOS/PlusMeter" --test -language 1 -zone 1
"$app/Contents/MacOS/PlusMeter" --test -language 2 -zone 2
