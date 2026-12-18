#!/bin/sh
set -eu
cd "$(dirname "$0")"
L=${LLD:-/opt/homebrew/share/android-commandlinetools/build-tools/36.0.0/lld}
mkdir -p build
clang -Oz -Wall -Werror -ffreestanding -mno-reference-types -mno-bulk-memory --target=wasm32 -c core.c -o build/core.o
"$L" -flavor wasm --no-entry --export=boot --export=event --export=settings --export=clock_set --export=state --export=scanline --export=touch build/core.o -o build/core.wasm
clang -Os -Wall -Werror -ffreestanding -target arm-none-eabi -mcpu=cortex-m4 -mthumb -c board.c -o build/board.o
"$L" -flavor gnu -T virtual.ld build/board.o -o build/virtual-only.elf
python3 -c 'import base64,pathlib as p; P=p.Path; P("WaveOS.html").write_text(P("shell.html").read_text().replace("@ART@",P("../Companion/Collection.html").read_text().split("<script id=\"art\">")[1].split("</script>")[0]).replace("@WASM@",base64.b64encode(P("build/core.wasm").read_bytes()).decode()))'
node tests.js
clang -Wall -Werror -fsanitize=address,undefined board_test.c -o build/board-test
build/board-test
