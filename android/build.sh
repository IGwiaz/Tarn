#!/bin/bash
# Builds out/Tarn.apk with Android's own command-line tools.
# Needs ANDROID_HOME, and the signing key in TARN_KEYSTORE (a file) with TARN_KEYSTORE_PASSWORD.
set -euo pipefail
cd "$(dirname "$0")"
BT=${BT:-$(ls -d "$ANDROID_HOME"/build-tools/* | grep -v rc | sort -V | tail -1)}; PF=${PF:-$ANDROID_HOME/platforms/android-36/android.jar}
B=${TARN_BUILD:-0}; V=${TARN_VERSION:-0.0}
rm -rf out && mkdir -p out/classes out/dex out/assets
cp -r ../app/fonts ../app/fonts.css out/assets/
python3 ../tools/stamp.py app out/assets/index.html
printf %s "$B" > out/assets/build.txt; printf %s "${TARN_HOME:-}" > out/assets/home.txt; cp ../SHELL_VERSION out/assets/shell.txt
"$BT/aapt2" compile --dir res -o out/res.zip
"$BT/aapt2" link -o out/app.apk -I "$PF" --manifest AndroidManifest.xml --version-code $((B + 10)) --version-name "$V" --java out/gen -A out/assets out/res.zip
javac -nowarn --release 11 -classpath "$PF" -d out/classes $(find java out/gen -name '*.java')
"$BT/d8" --release --min-api 29 --lib "$PF" --output out/dex $(find out/classes -name '*.class')
(cd out/dex && zip -q ../app.apk classes.dex)
"$BT/zipalign" -f -p 4 out/app.apk out/aligned.apk
"$BT/apksigner" sign --ks "$TARN_KEYSTORE" --ks-pass env:TARN_KEYSTORE_PASSWORD --out out/Tarn.apk out/aligned.apk
"$BT/apksigner" verify out/Tarn.apk && ls -la out/Tarn.apk
