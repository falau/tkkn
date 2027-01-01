# TKKN for Mac and the web

- **Mac** — Double-click **TKKN.app** in Finder.
- **Browser** — Open [web/index.html](web/index.html) directly. Choose the
  starting bullet count and press Start. Move with the arrow keys or drag
  on the playfield. The page works offline.

Keep the original `TKKN.EXE` for rebuilds. See [method.md](method.md) for
the translation method and tests. The last two shortcuts below are for the Mac app.

| Key | Action |
| --- | --- |
| Return or Space | Start, pause, resume, or advance through the results |
| Arrow keys | Move the ship to avoid the projectiles |
| Esc | Pause |
| Control-Command-F | Toggle full screen |
| Command-Q | Quit |

The game pauses when its window loses focus. Press Return to resume.
The results show survival time (生存時間) and projectile count (弾数).
The title screen accepts the original difficulty commands. Type `chicken`
for 30 projectiles, `hequil` for 100, or `butterfly` for 200.
Type `reset` to restore the default settings.

## In-game messages

![Graze feedback and a guided bullet warning during play](docs/gameplay.png)

The upper left shows 絶妙! for a close call. Further qualifying grazes
can add exclamation marks, up to ten. The upper right identifies a special
attack. In this example, 誘導弾投下 indicates guided projectiles.

## Port and test log

- Identified 特訓 Ver0.02β by びいっ! in the supplied Win32 file.
  Checked its SHA-256 before and after the port. The file stayed unchanged.
- Used Capstone to read the original x86 instructions. Generated C for
  initialization, input and gameplay. Compiled it with Clang for arm64.
  The app includes the original data, sprites, and window icon.
- Used AppKit for the window and keyboard, and Core Text for Japanese text.
  The Mac font differs from the original Windows font. The normal game uses
  the original 16 ms interval. The optional unlimited mode uses 8 ms.
  Windows dialogs, joystick support and system shutdown are omitted.
- Compared 176 consecutive playfield checksums against the original x86
  frame routine in QEMU using the same initial state and inputs. All matched.
  QEMU was used only for development.
- Ran 100 automated rounds and checked the title, movement, pause, results,
  rank and restart. Checked the Mac view with a simulated Return key, a live
  timer and offscreen drawing. AddressSanitizer and UndefinedBehaviorSanitizer
  passed the built-in tests.
- Verified the local signature and launched the bundled executable in test
  mode. The development session had no access to the Mac desktop, so a
  visible Finder launch remains unverified.
- Fixed the Mac text layout after reproducing clipped and mixed labels.
  The game copies parts of a single image. Each Japanese character now
  occupies 16 pixels and each exclamation mark occupies 8 pixels.
  Checked the final screen pixels for all ten attack codes and all ten
  graze counts. Confirmed both labels together in a simulated round.

## Rebuild

Run `./build.sh` for the Mac app or `./build-web.sh` for the standalone
page. See [build requirements](method.md#rebuild-on-this-mac).
