# TKKN · 特訓'99

Dodge the bullets and survive as long as you can. The Mac app and the
offline web page run the game logic translated from the original Windows file.

![A close call and a guided bullet warning](docs/gameplay.png)

## Play

- **Browser** — Open [TKKN on GitHub Pages](https://falau.github.io/tkkn/)
  after deployment. For offline play, open the locally built `web/dist/index.html`.
  Select 75%, 100%, 125%, 150% or 200% to resize the window during play.
  The default is 150%. The game fits the window to the available space.
- **Mac** — Build locally and double-click `TKKN.app`. The playfield starts
  at 320 × 240 points. Drag a window edge to resize it.

| Control | Action |
| --- | --- |
| Return or Space | Start, pause, resume, or advance through results |
| Arrow keys | Move the ship |
| Esc | Pause |
| Drag on the playfield | Move in the browser |
| Control-Command-F | Toggle full screen on Mac |
| Command-Q | Quit on Mac |

The game pauses when its window loses focus. The upper left shows close
calls (絶妙!). The upper right warns of special attacks. The results show
survival time (生存時間) and bullet count (弾数).

Choose a starting bullet count in the browser or type a command on the title
screen. Use `chicken` for 30, `hequil` for 100, `butterfly` for 200, or
`reset` for the default 50.

## Build

On a Mac with the [required tools](docs/method.md#build-and-test), run
`./build.sh` to translate the game once and build both versions.
For separate steps, use the following commands.

```sh
./build.sh translate
./build.sh macos
./build.sh web
```

The Mac app uses a local ad hoc signature and stays out of Git and Pages.
The [Pages workflow](.github/workflows/pages.yml) publishes only the web
build. See [the porting method](docs/method.md) for the project layout,
tests, and [Pages setup](docs/method.md#publish-on-github-pages).

## Credits

- **Original game** — [特訓'99](https://bee.in.coocan.jp/tk/) by びいっ!
  (© 1999), credited in the supplied Ver0.02β executable.
- **Translation, Mac port, and web port** — Gpt-6.3 Astra.
