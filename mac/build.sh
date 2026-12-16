#!/bin/bash
# Builds out/Tarn.app on a Mac, for Apple silicon and Intel. Needs Apple's Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"
rm -rf out; A=out/Tarn.app/Contents; mkdir -p "$A/MacOS" "$A/Resources/web"
cp -R ../app/fonts ../app/fonts.css "$A/Resources/web/"; cp Tarn.icns "$A/Resources/"
python3 ../tools/stamp.py app "$A/Resources/web/index.html"
printf %s "${TARN_BUILD:-0}" > "$A/Resources/build.txt"; cp ../SHELL_VERSION "$A/Resources/shell.txt"
sed -e "s/@VERSION@/${TARN_VERSION:-0.0}/" -e "s/@BUILD@/${TARN_BUILD:-0}/" Info.plist > "$A/Info.plist"
xcrun clang -fobjc-arc -O2 -Wall -arch arm64 -arch x86_64 -mmacosx-version-min=12.0 -framework Cocoa -framework WebKit -framework MediaPlayer -o "$A/MacOS/Tarn" main.m
codesign --force --sign - out/Tarn.app && codesign --verify --strict out/Tarn.app
(cd out && ditto -c -k --keepParent Tarn.app Tarn-Mac.zip) && ls -la out/Tarn-Mac.zip
