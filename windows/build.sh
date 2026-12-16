#!/bin/bash
# Builds out/Tarn.exe (64-bit Windows) on any system with the Zig compiler: pip install ziglang==0.17.1
set -euo pipefail
cd "$(dirname "$0")"; B=${TARN_BUILD:-0}; V=${TARN_VERSION:-0.0}
rm -rf out && mkdir -p out/src && cp main.cpp tarn.rc tarn.ico tarn.manifest WebView2Loader.dll ../app/fonts.css ../app/fonts/*.woff2 out/src/
python3 ../tools/stamp.py app out/src/index.html
cat > out/src/build.h <<H
#define TARN_BUILD $B
#define TARN_SHELL $(cat ../SHELL_VERSION)
#define TARN_HOME L"${TARN_HOME:-}"
#define TARN_V $(echo "$V" | awk -F. '{print int($1)","int($2)","int($3)",0"}')
#define TARN_VS "$V"
H
(cd out/src && python3 -m ziglang rc /:target x64 /fo ../tarn.res tarn.rc)
python3 -m ziglang c++ -target x86_64-windows-gnu -O2 -s -std=c++17 -fms-extensions -w -municode -Iinc -Iout/src -o out/Tarn.exe out/src/main.cpp out/tarn.res -Wl,--subsystem,windows -lole32 -lshell32 -lshlwapi -ldwmapi -luser32 -lgdi32 -luuid
ls -la out/Tarn.exe
