# How we revived TKKN.EXE

We used **static binary translation**. A build tool reads the original Intel
instructions and writes C code. Clang compiles that code for Apple silicon
or WebAssembly. Both versions use the same game logic and data.

| Input or output | Purpose |
| --- | --- |
| `TKKN.EXE` | Original 32-bit Windows program, 特訓 Ver0.02β |
| [TKKN.app](TKKN.app) | Standalone Apple silicon application |
| [web/index.html](web/index.html) | Standalone game for a browser with WebAssembly |

## 1. Identify the game and its dependencies

The supplied file is a 34,816-byte PE32 executable. Its strings use Shift-JIS.
The file contains the game code, sprites, palette logic, messages, and rank table.
It calls Windows for graphics, input, and timing.

The translator checks the SHA-256 digest before reading any fixed address.
Keep the original file unchanged. A different release can move code or data
and would need a new analysis.

## 2. Translate the game routines

[translate.py](src/translate.py) uses Capstone to decode x86 instructions.
It follows branches, calls and eight jump tables from three entry points.

| Original address | Function |
| --- | --- |
| `0x401258` | Initialize game data and settings |
| `0x4013e0` | Process window and keyboard messages |
| `0x402f14` | Update and draw one frame |

Following control flow matters because the executable mixes instructions
and data in the same section. The translator emits a temporary `tkkn.h`.
It preserves register widths, signed comparisons, stack operations, and
the original offsets of game data. It selects the game's non-MMX drawing path.

## 3. Replace the Windows services

[game.h](src/game.h) stores the original 32-bit addresses in a bounded memory
array. It provides the drawing and input functions that the game uses.
The game still calculates movement, bullet trajectories, collisions, and scores.

The original playfield is a 320 × 240 bitmap with one palette index per pixel.
The renderer reads its rows from bottom to top, applies the palette, then
combines the text and playfield. A host clock advances the game in 16 ms
steps by default. The optional unlimited mode uses an 8 ms step.

The two upper messages share one 544 × 16 image. The game copies different
rectangles for each attack and graze count. A proportional font shifted
the boundaries in the first port. We fixed this by drawing Japanese characters
in 16-pixel cells and exclamation marks in 8-pixel cells.

![The graze message and attack warning in a running game](docs/gameplay.png)

## 4. Build for each platform

- **Mac.** [game.m](src/game.m) draws text with Core Text. [main.m](src/main.m)
  uses AppKit for the window, keyboard, and timer. Clang builds an arm64
  executable. The build script signs the application locally.
- **Browser.** [font.m](src/font.m) renders the required characters at build
  time. [web.c](src/web.c) uses these images to draw text in WebAssembly.
  [page.html](src/page.html) sends keyboard and pointer input to the game
  and displays the pixels on a canvas. The build embeds the module, graphics,
  and icon in one HTML file. The browser needs no local server, network
  connection, or installed Japanese font to draw the game.

Neither version needs Windows, Wine, QEMU, or the EXE at play time.
The ports omit Windows dialogs, joystick support, and shutdown calls.
The translator is specific to this release of TKKN.

## 5. Verify behavior and final pixels

We ran the original x86 frame routine in QEMU during development. With the
same initial game state and input sequence, the Mac build matched all 176
playfield checksums. These checks cover gameplay before the text overlay.

The build tests also check final pixels for ten attack codes and ten graze
counts. The web build compares the displayed labels against the native text
image. The WebAssembly module also completed 100 simulated rounds.
Headless Chrome opened the file directly and exercised keyboard input,
emulated touch input, pause, difficulty selection, results, and restart.

## Rebuild on this Mac

From the project directory, run either command.

| Command | Output | Tools |
| --- | --- | --- |
| `./build.sh` | `TKKN.app` | Python 3, Homebrew Capstone 5, Apple Command Line Tools |
| `./build-web.sh` | `web/index.html` | Same tools plus Homebrew LLVM, Node.js, and either `wasm-ld` or Rust's bundled linker |

Both scripts run tests before copying the rebuilt executable or page.
To use the browser version, open **web/index.html** directly. A static host
can serve the same file unchanged. The page contains the game itself.
