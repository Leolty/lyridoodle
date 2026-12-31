# Contributing

Bug reports, ideas and pull requests are welcome. If the words are off, the title of the song and where its lyrics came from (click the dachshund in the menu bar) help most. Please leave the lyrics themselves out of issues, tests and pictures.

## What it should stay

- **The tool is on the word.** The tip of his nose or of her tail is where the voice is, in every frame.
- **One draws, the other is quiet.** Nobody rushes, and nobody pulls your eye away from the words.
- **Words come first.** Readable on any wallpaper, never cut, never scrolling.
- **It’s out of the way.** No player, no window over your work, and nothing that catches a click.
- **It’s light.** Nothing is drawn when nothing moves.
- **It sends a title and an artist,** and nothing else.

## Trying it out

You need macOS 14 or later and the Command Line Tools with Swift 6.1. There are no dependencies.

```sh
scripts/test.sh          # plays songs of every shape, frame by frame, and looks for mistakes
scripts/build.sh         # makes build/Lyridoodle.app. Quit the installed one before you open it
scripts/site.sh          # shows the project page on http://localhost:4322/lyridoodle/
```

Without music, choose **Rehearse on the Dock** in the menu of the dachshund while **Follow Apple Music** is off.

## How it’s put together

Everything on the Dock is worked out from one number, the time in the song. Nothing remembers the last frame, so skipping and pausing need no special care.

| File in `Sources/Lyridoodle` | What it does |
| --- | --- |
| `Conductor`, `Music`, `Playback` | Follow Apple Music, keep the clock steady and go from one song to the next |
| `Lookup`, `Lyrics`, `Archive` | Find lyrics, read LRC and TTML, and keep them for a while |
| `Score` | Splits the lyrics into rows and gives each a singer and a place |
| `Opening`, `Trip`, `Plan` | The title, the ways back, and who does what at any moment |
| `Acting`, `Rig`, `Puppet` | A pose, and the skeleton that takes it |
| `Form`, `Coat`, `Painter` | The shapes, the fur and the light, in Metal |
| `Stage`, `Lettering`, `Touch` | The words, the paint, the crumbs, and putting it all together |
| `Dock`, `Ticker` | Where the Dock is and how its icons grow, and when to draw |
| `Settings`, `Preview`, `Style`, `Typeface`, `Pigment` | The window, and what the words look like |

The page in [`docs`](docs) has no build step and no libraries. `page/animals.js` and `page/song.js` are the same animals and the same plan again in JavaScript. If you change `Puppet`, `Trip` or `Plan`, change them there, too. If you change a shape or the fur, run `python3 Tools/shader.py`, which translates the shader.

`node Tools/pictures.mjs` draws the pictures of the README and the page, and `node Tools/icon.mjs` draws the icon. They need Node 22, Google Chrome and Python with Pillow. The animated README demo also uses `img2webp` from libwebp (`brew install webp`).

## Releasing

1. Put the new number into `VERSION`, and what is new into `CHANGELOG.md`.
2. Push a tag such as `v1.2.0`. GitHub runs the tests, builds the disk image and publishes it with that part of the changelog.

### Local release checks

On a Mac with Metal and a visible bottom Dock, run `LYRIDOODLE_DOCK_TEST=1 scripts/test.sh` to include a silent on-screen test. It checks seeking while a timing upgrade is pending, then verifies that the overlay and display ticker stop.

- Run `scripts/test.sh` and `scripts/build.sh --dist`. For a notarized image, set `SIGN_IDENTITY` to your Developer ID Application signing identity and `NOTARY_PROFILE` to a saved notarytool keychain profile before building. Keep credentials out of the repository. The default CI build still signs ad hoc.
- Install the DMG on a clean Mac, then upgrade a previous installation. Check Automation denial and recovery for each player, login launch, switching while both players run, and paused and stopped playback.
- Check macOS 14 and the current system, Intel and Apple silicon, standard and Retina displays. Move the Dock between displays, change magnification and enter a full-screen Space. Try widths near 340 and 380 points.
- Launch the executable with `LYRIDOODLE_PACING=1` to log aggregate target intervals every 300 active frames. Close Settings during live measurements. Test fast handovers, long gaps, skipped tracks, seeking and cover changes. Compare speakers and Bluetooth with both estimated and word timing. Keep song names and lyrics out of logs.
