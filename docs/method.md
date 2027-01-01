# How we revived 特訓'99

We used **static binary translation**. A build tool reads the Intel instructions
in [TKKN.EXE](../original/TKKN.EXE) and writes C. [Clang](https://clang.llvm.org/)
compiles the same game logic for Apple silicon and [WebAssembly](https://webassembly.org/).
Both outputs run without Windows or an emulator.

## Identify the game

The original is a 34,816-byte PE32 executable. Its Shift-JIS strings identify
[特訓'99](https://bee.in.coocan.jp/tk/), Ver0.02β, by びいっ!
The file contains the game code, sprites, palette logic, messages, and rank table.
It calls Windows for graphics, input, and timing.

The translator checks the SHA-256 digest before it reads any fixed address.
Keep the original file unchanged. A different release can move code or data
and would need a new analysis.

## Translate the game once

The [Python](https://www.python.org/) [translator](../translate/translate.py)
uses [Capstone](https://github.com/capstone-engine/capstone) to decode x86
instructions. It follows branches, calls and eight jump tables from three
entry points.

| Original address | Function |
| --- | --- |
| `0x401258` | Initialize game data and settings |
| `0x4013e0` | Process window and keyboard messages |
| `0x402f14` | Update and draw one frame |

Following control flow matters because the executable mixes instructions
and data in the same section. The translator preserves register widths,
signed comparisons, stack operations, and game data offsets. It selects the
game's non-MMX drawing path. It writes the C header and window icon to
`build/translated/`. Both builds consume those files.

## Replace the Windows services

The [shared code](../common/game.h) maps the original 32-bit addresses
to a bounded memory array. It implements the drawing and input calls that
the game needs. The original routines still calculate movement, trajectories,
collisions, and scores. The host clock advances the game in 16 ms steps by
default. The optional unlimited mode uses an 8 ms step.

The playfield is a 320 × 240 bitmap with one palette index per pixel.
The renderer reads its rows from bottom to top, applies the palette, then
combines the text and playfield.

The two upper messages share one 544 × 16 image. The game copies different
rectangles for each attack and graze count. A proportional font shifted
the boundaries in the first port. We fixed this by drawing Japanese characters
in 16-pixel cells and exclamation marks in 8-pixel cells.

![The graze message and attack warning](gameplay.png)

## Build for each platform

- **Mac** — [game.m](../macos/Sources/game.m) draws text with
  [Core Text](https://developer.apple.com/documentation/coretext).
  [main.m](../macos/Sources/main.m) uses
  [AppKit](https://developer.apple.com/documentation/appkit) for the window,
  keyboard, and timer. The [build script](../build.sh) compiles an arm64
  executable and signs it locally. The app starts at one point per game pixel.
- **Browser** — [font.m](../web/tools/font.m) renders the required characters
  on the build Mac. [game.c](../web/src/game.c) uses these images to draw text
  in WebAssembly. [index.html](../web/src/index.html) sends keyboard and
  pointer input to the game and displays the pixels on a canvas. The build
  embeds the module, graphics, and icon in one HTML file. The 150% setting
  keeps the previous 800 × 600 playfield on a large display. Resizing changes
  only the display scale.

Neither version needs the EXE at play time. The ports omit Windows dialogs,
joystick support, and shutdown calls. The Mac font differs from the original
Windows font.

## Build and test

Use an Apple silicon Mac with Apple Command Line Tools and Python 3.10 or
later. Install the [translator dependencies](../translate/pyproject.toml)
in a virtual environment. The translator can also use Homebrew Capstone 5
directly on an offline Mac.

```sh
python3 -m venv .venv
. .venv/bin/activate
python3 -m pip install ./translate
./build.sh translate
```

Run either platform build from the project root. Rerun translation after
changing the translator. With no arguments, `./build.sh` runs all three stages.

| Command | Output | Additional tools |
| --- | --- | --- |
| `./build.sh macos` | `TKKN.app` | None |
| `./build.sh web` | `web/dist/index.html` | [Node.js](https://nodejs.org/), Clang with a wasm32 target, and [wasm-ld](https://lld.llvm.org/WebAssembly.html) or the linker bundled with [Rust](https://www.rust-lang.org/) |

Both builds run tests before copying the final output. Set `WASM_CC` to
another Clang executable if the default compiler lacks the wasm32 target.

During development, we ran the original x86 frame routine in
[QEMU](https://www.qemu.org/). With identical initial state and inputs,
the Mac build matched all 176 playfield checksums. These checks cover gameplay
before the text overlay.

The [Mac tests](../macos/Tests/test.m) also check the initial view size
and final pixels for ten attack codes and ten graze counts. The
[web tests](../web/tests/game.test.mjs) compare labels with the native
text image. We ran 100 simulated rounds in WebAssembly and used
[headless Chrome](https://developer.chrome.com/docs/chromium/headless)
to check keyboard input, touch controls, all five sizes, pause, difficulty
selection, results, and restart.

## Publish on GitHub Pages

In the repository's **Settings → Pages**, set **Source** to
**GitHub Actions**. See GitHub's [publishing source instructions](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site#publishing-with-a-custom-github-actions-workflow).

Push to `main` or run **Publish TKKN** on `main` from the Actions tab.
The [workflow](../.github/workflows/pages.yml) translates the game, builds
and tests the page on macOS, and uploads only `web/dist/`. A separate job
[deploys the Pages artifact](https://docs.github.com/en/pages/getting-started-with-github-pages/using-custom-workflows-with-github-pages).
The expected address is [falau.github.io/tkkn](https://falau.github.io/tkkn/).
