# Lyridoodle

A pencil dachshund and a paintbrush fox draw the words to your music on the Mac Dock.

![The dog finds a moon in his shoe while the fox waits on the Dock](docs/still.png)

The dog writes with his nose. On a long note he stretches out and howls. When he runs out of Dock, the fox is waiting at the other end. She paints the next line with her tail while he rubs out the last one with his pink eraser. When it’s his turn again, she closes her eyes, rises onto her hind paws and wipes away her brushwork with her nose.

[Open the silent rehearsal](docs/index.html) to see them trade places. Try letting them nap.

## Run it locally

You'll need a Metal-capable Mac running macOS 14 or later, Swift 6.1 or later and a Dock that stays visible along the bottom.

```sh
scripts/build.sh
open build/Lyridoodle.app
```

The app starts with a silent rehearsal. Click the pencil in the menu bar, choose **Settings**, then turn on **Follow Apple Music**. Allow Lyridoodle to read Music's current track when macOS asks. You can change that permission in System Settings under Privacy & Security → Automation. This is a locally signed development build.

Click the evening sky in **Settings** to see the handoff again. With automatic choices enabled and no song playing, each click tries another fictional track. The pop, folk, jazz and rock samples stay local.

**By genre** chooses lettering from the genre Music provides. Unknown genres use Rounded. Pick a specific face to keep it across songs. **Per song** picks a repeatable paint color from the title and artist. Choose a swatch for the same paint every time.

The overlay passes clicks through. Bring the pointer close and the words fade around it. Pause to see who looks up. When playback stops, the dachshund puts his chin on his paws and the fox curls up behind her tail. They wake up one at a time, wave and walk off.

## Where the words come from

Lyridoodle sends the song title and artist to LRCLIB. It checks recording length locally. When word timing is missing, it searches the public AMLL catalog locally and downloads candidate TTML files from GitHub by their catalog filenames. Genre, playback position and recording length stay on the Mac. The app uses an ephemeral network session and keeps up to six matched lyric sheets in memory.

The pencil menu identifies the timing source. When a search takes a moment, the dachshund comes out to sniff around. The first match can start immediately. If a more detailed match arrives during a line, the switch waits for the next vocal entrance. With line timing alone, Lyridoodle estimates how long to spend on each word. Matching and sync can vary by version. If no timed lyrics match, the overlay stays clear.

## Inside

- `Score.swift` measures lines with Core Text and schedules passes across the available width.
- `Playback.swift` reconciles Music position samples and chooses when to switch timing sources.
- `Settings.swift` and `Twilight.swift` embed a second stage in the settings window.
- `Rig.swift` and `Acting.swift` put the writing tip on the current word. `Puppet.swift` poses the skeleton, face and paws around that point. The pause clock runs independently of the lyric clock.
- `Form.swift` sculpts the 3D characters, including the inset eyes and moving jaws. `Coat.swift` dyes and lights them as short dense plush, with glass eyes, a tin ferrule and wet paint. `Painter.swift` shares the compiled shaders between the Dock and Settings. The live app draws two small tiles. The preview page uses exported animation.
- `Dock.swift` estimates the magnified edge from window hit tests. Magnification is approximate, especially between icons.
- `Stage.swift`, `Lettering.swift` and `Touch.swift` assemble the transparent overlay, cached glyphs and paint marks.

## Check a change

```sh
scripts/test.sh
scripts/portraits.sh Characters --motion
mkdir -p build/check
open -gn build/Lyridoodle.app --args --inspect "$PWD/build/check" --acting
```

The portraits go to `build/portraits`. Inspection mode uses the original rehearsal and captures only its own windows on macOS 14.4 or later. The acting sequence pauses, stops and exits. Keep the sample words original in tests, screenshots and web assets.

With the two original reference PNGs in `art/`, run `scripts/portraits.sh --compare` and open `build/comparison/index.html`. This local report embeds the artwork and ten offscreen Metal renders. It compares silhouettes at a common 40 pt height, includes a crossfade and a split view, and exports JSON for comparing revisions. Use the three-quarter pose for the slim drawing and the front, profile and rear views for the turnaround. Dock idle shows how much the pose alone changes the scores. The angles and reference masks are estimates.

Regenerate the preview with `scripts/page.sh` and the WebP command-line tools. Open `docs/index.html` directly. The app icon keeps the earlier illustrated dog. The `--icon` option on the portrait tool draws a new icon set from the current rig, so it will look different.
