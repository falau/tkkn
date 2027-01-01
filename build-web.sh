#!/bin/sh
set -eu
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 src/translate.py > "$work/tkkn.h"
clang -fobjc-arc -I"$work" src/font.m -framework Cocoa -framework CoreText -o "$work/font"
"$work/font" "$work/banner.bin" > "$work/font.h"
using_clang=${WASM_CC:-/opt/homebrew/opt/llvm/bin/clang}
"$using_clang" --target=wasm32 -mbulk-memory -ffreestanding -Oz -I"$work" -c src/web.c -o "$work/game.o"
if command -v wasm-ld >/dev/null; then
    set -- wasm-ld
else
    set -- "$(rustc --print sysroot)/lib/rustlib/$(rustc -vV | sed -n 's/^host: //p')/bin/rust-lld" -flavor wasm
fi
"$@" --no-entry --export-memory --strip-all "$work/game.o" -o "$work/game.wasm"
python3 - "$work" <<'PY'
from base64 import b64encode
from pathlib import Path
import struct, sys
work = Path(sys.argv[1])
template = Path('src/page.html').read_text()
binary = b64encode((work/'game.wasm').read_bytes()).decode()
exe = Path('TKKN.EXE').read_bytes()
rva, length = struct.unpack_from("<II", exe, 0x75f0)
ico = struct.pack("<HHHBBBBHHII",0,1,1,32,32,16,0,1,4,length,22)
icon = b64encode(ico + exe[rva-0x4c00:rva-0x4c00+length]).decode()
(work/'index.html').write_text(template.replace('ICON_BASE64', icon).replace('WASM_BASE64', binary))
PY
node src/test-web.mjs "$work/index.html" "$work/banner.bin"
mkdir -p web
cp "$work/index.html" web/index.html
