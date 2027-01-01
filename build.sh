#!/bin/sh
set -eu
cd "$(dirname "$0")"
generated="$PWD/build/translated"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

translate() {
    python3 translate/translate.py
}

require_translation() {
    for output in "$generated/tkkn.h" "$generated/icon.ico"; do
        if [ ! -s "$output" ]; then
            echo "Missing $output. Run ./build.sh translate first." >&2
            exit 1
        fi
    done
}

build_macos() {
    require_translation
    app="$PWD/TKKN.app"
    clang -arch arm64 -mmacosx-version-min=14.0 -O2 -Wall -fobjc-arc \
        -Icommon -Imacos/Tests -I"$generated" macos/Sources/main.m \
        -framework Cocoa -framework CoreText -o "$work/TKKN"
    (cd "$work"; ./TKKN --test)
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    cp macos/Resources/Info.plist "$app/Contents/"
    cp "$work/TKKN" "$app/Contents/MacOS/"
    sips -s format icns "$generated/icon.ico" --out "$app/Contents/Resources/TKKN.icns" >/dev/null
    codesign --force --sign - "$app"
    codesign --verify --strict "$app"
}

build_web() {
    require_translation
    clang -fobjc-arc -Icommon -Imacos/Sources -I"$generated" web/tools/font.m \
        -framework Cocoa -framework CoreText -o "$work/font"
    "$work/font" "$work/banner.bin" > "$work/font.h"
    "${WASM_CC:-clang}" --target=wasm32 -mbulk-memory -ffreestanding -Oz \
        -Icommon -I"$generated" -I"$work" -c web/src/game.c -o "$work/game.o"
    if command -v wasm-ld >/dev/null; then
        set -- wasm-ld
    else
        host=$(rustc -vV | sed -n 's/^host: //p')
        set -- "$(rustc --print sysroot)/lib/rustlib/$host/bin/rust-lld" -flavor wasm
    fi
    "$@" --no-entry --export-memory --strip-all "$work/game.o" -o "$work/game.wasm"
    python3 - "$work" "$generated" <<'PY'
from base64 import b64encode
from pathlib import Path
import sys
work, generated = map(Path, sys.argv[1:])
page = Path('web/src/index.html').read_text()
for token, path in [('ICON_BASE64', generated/'icon.ico'), ('WASM_BASE64', work/'game.wasm')]:
    page = page.replace(token, b64encode(path.read_bytes()).decode())
(work/'index.html').write_text(page)
PY
    node web/tests/game.test.mjs "$work/index.html" "$work/banner.bin"
    mkdir -p web/dist
    cp "$work/index.html" web/dist/index.html
}

case "${1:-all}" in
    translate) translate ;;
    macos) build_macos ;;
    web) build_web ;;
    all) translate; build_macos; build_web ;;
    *) echo "Usage: ./build.sh [translate|macos|web|all]" >&2; exit 2 ;;
esac
