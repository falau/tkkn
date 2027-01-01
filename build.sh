#!/bin/sh
set -eu
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
app="$PWD/TKKN.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
python3 src/translate.py > "$work/tkkn.h"
clang -arch arm64 -mmacosx-version-min=14.0 -O2 -Wall -fobjc-arc -I"$work" \
    src/main.m -framework Cocoa -framework CoreText -o "$work/TKKN"
(cd "$work"; ./TKKN --test)
cp src/Info.plist "$app/Contents/"
cp "$work/TKKN" "$app/Contents/MacOS/"
# Use the original window icon (resource group 101).
python3 - "$work" <<'PYICON'
from pathlib import Path
import struct, sys
exe = Path("TKKN.EXE").read_bytes()
rva, length = struct.unpack_from("<II",exe,0x75f0)
header = struct.pack("<HHHBBBBHHII",0,1,1,32,32,16,0,1,4,length,22)
Path(sys.argv[1],"icon.ico").write_bytes(header + exe[rva-0x4c00:rva-0x4c00+length])
PYICON
sips -s format icns "$work/icon.ico" --out "$app/Contents/Resources/TKKN.icns" >/dev/null
codesign --force --sign - "$app"
codesign --verify --strict "$app"
