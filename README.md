<p align="center">
  <a href="https://leoii22.com/lyridoodle/">
    <img src="docs/pictures/banner.webp" width="880" alt="Lyridoodle. Lyrics, drawn on your Dock. Still Standing by Phoebe Bridgers is playing, and a fox with a paintbrush for a tail and a dachshund with a pencil for a nose draw it above the Dock, one line each.">
  </a>
</p>

<p align="center">Play a song in Apple Music.<br>A dachshund and a fox take turns drawing every word as it’s sung.</p>

<p align="center">
  <a href="https://github.com/Leolty/lyridoodle/releases/latest/download/Lyridoodle.dmg"><img src="docs/pictures/download.png" width="256" alt="Download for Mac"></a>
  <a href="https://leoii22.com/lyridoodle/"><img src="docs/pictures/demo.png" width="256" alt="Watch the demo"></a>
</p>

<p align="center">Free · macOS 14+ · Apple silicon &amp; Intel</p>

<p align="center">
  <a href="https://github.com/Leolty/lyridoodle/releases/latest"><img src="https://img.shields.io/github/v/release/Leolty/lyridoodle?sort=semver&label=release&style=flat-square&labelColor=1f2a3c&color=12616b" alt="Latest release"></a>
  <a href="https://github.com/Leolty/lyridoodle/actions/workflows/test.yml"><img src="https://img.shields.io/github/actions/workflow/status/Leolty/lyridoodle/test.yml?branch=main&label=tests&style=flat-square&labelColor=1f2a3c" alt="Tests"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-12616b?style=flat-square&labelColor=1f2a3c" alt="MIT License"></a>
  <img src="https://img.shields.io/badge/built_by-Claude_Opus_5.6_%2B_GPT--6.3_Astra-12616b?style=flat-square&labelColor=1f2a3c" alt="Built by Claude Opus 5.6 and GPT-6.3 Astra">
</p>

<p align="center"><img src="docs/pictures/film.webp" width="860" alt="Three songs on the Dock, one after the other: Still Standing, Everything is romantic and Kyoto. First the dachshund writes the title and erases it. Then the two take turns, one line each. Whoever has finished clears the line away."></p>

<table>
  <tr>
    <td align="center" width="50%"><img src="docs/pictures/pencil.webp" width="400" alt="A small brown dachshund, long as a pencil, with a sharpened tip on his nose and a pink eraser on his tail"><br><b>He writes with his nose</b><br>and corrects with his tail</td>
    <td align="center" width="50%"><img src="docs/pictures/brush.webp" width="400" alt="A small orange fox whose tail is a paintbrush with wet pink paint on it"><br><b>She paints with her tail</b><br>and dusts the words away with it</td>
  </tr>
</table>

## Never in your way

<table>
  <tr>
    <td align="center" width="50%"><img src="docs/pictures/clear.webp" width="400" alt="Kyoto by Phoebe Bridgers. The words fade where the pointer is."><br><b>There’s no window</b><br>clicks go through, words fade at the pointer</td>
    <td align="center" width="50%"><img src="docs/pictures/doodless.webp" width="400" alt="The Louvre by Lorde. A line in the middle of the Dock, without the animals."><br><b>Or go Doodless</b><br>only the words, when you’d like it quiet</td>
  </tr>
</table>

No player, no playlist and no dark box behind the text. When your Dock icons grow, the animals climb over them. When the music stops, they leave.

## However the song goes

- **A new song** begins with its title and its artist. If the singing starts right away, they go in small letters on the right.
- **A fast one** leaves no time to walk back, so they hop.
- **A long solo** is for a short nap. Three small dots count you back in.
- **A held word** stays with the voice, and rises a little while it lasts.
- **A pause** stops them in the middle of a letter, and they look up at you.
- **A line is never cut** and never scrolls. Only one that’s longer than your whole Dock goes over two rows.

Ten songs I love, on my Dock:

<p align="center"><img src="docs/pictures/songs.webp" width="860" alt="Ten songs with their covers and a line of each: Still Standing and Kyoto by Phoebe Bridgers, Everything is romantic by Charli xcx and Caroline Polachek, The Subway by Chappell Roan, Venice Bitch by Lana Del Rey, The Louvre by Lorde, cowboy like me and Holy Ground by Taylor Swift, Tonight by PinkPantheress, and Welcome to My Island by Caroline Polachek"></p>

## Make it yours

<table>
  <tr>
    <td width="46%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/pictures/settings-dark.webp">
        <img src="docs/pictures/settings.webp" width="380" alt="Settings. The two animals draw on a small Dock at the top. Below are Follow Apple Music, Doodless, twelve kinds of lettering, the size, and the paint.">
      </picture>
    </td>
    <td>
      <b>Doodless:</b> only the words. It’s in the menu, too.<br><br>
      <b>Lettering and paint:</b> they follow the song, or you choose from twelve of each.<br><br>
      <b>Size:</b> small, medium or large.<br><br>
      <b>Timing:</b> a little earlier or later, for headphones that lag.<br><br>
      <b>The rest:</b> one more place to look for lyrics, and opening at login.
    </td>
  </tr>
</table>

The dachshund in the menu bar says what’s playing and where the lyrics came from. It also hides them, and it takes **a lyrics file of your own** for the song that’s on, as LRC or TTML.

## Installing

1. Open [Lyridoodle.dmg](https://github.com/Leolty/lyridoodle/releases/latest/download/Lyridoodle.dmg) and drag Lyridoodle into your Applications folder.
2. Open it. The first time, macOS says that it can’t check the app. Click **Done**, open **System Settings > Privacy & Security**, scroll down and click **Open Anyway**. You only need to do this once.
3. Turn on **Follow Apple Music**. Allow access to Music when macOS asks, then play a song.

macOS asks because Lyridoodle isn’t notarized by Apple, which requires a paid developer membership. [Apple explains the steps here](https://support.apple.com/102445). If you would rather not override the check, you can [build the app yourself](#building).

They need a Dock at the bottom of the screen that doesn’t hide.

## Light and private

**They cost very little.** Measured on an M1 Pro:

| | One CPU core |
| --- | --: |
| Writing, 60 frames a second | about 6% |
| Asleep during a long break | about 2% |
| The music is paused or off | under 0.3% |

These are the app’s own numbers. Showing any animation also gives macOS’s window server some work.

**They keep to themselves.** There is no account and there are no statistics. This is everything that goes online:

| | What it gets |
| --- | --- |
| [LRCLIB](https://lrclib.net) | the title and the artist of the song |
| [AMLL](https://github.com/amll-dev/amll-ttml-db) on GitHub | Lyridoodle searches a downloaded catalog locally and requests matching files by name |
| LyricsDB, only if you switch it on | the title and the artist of the song |

Downloaded lyrics are reused for up to a week. Older files are cleared on launch and when saving new matches. The album cover is only looked at here.

## Where the timing comes from

Some songs come with the time of every word. For those, the animals follow the timestamps in the lyrics. Others only say when a line begins. Then Lyridoodle works out the words from their length and their punctuation. The menu tells you which one you’re looking at.

Lyridoodle checks the title, artist and featured credits from LRCLIB and AMLL and compares timing with the recording length. If nothing fits, he signs the title and they leave the Dock empty, rather than draw you the wrong words.

## 2.0 preview

The [current download](https://github.com/Leolty/lyridoodle/releases/latest) is 1.2.1 for Apple Music. [Build from source](#building) to try these changes.

- **Lettering** automatically picks from six quieter faces by genre. All twelve are still available by hand.
- **Choose Lyrics…** lets you preview and remember a different timed version for a song. Pick **Use Automatic Lyrics** to switch back.
- **Spotify for Mac** is experimental. Pick your player in Settings. Album names and Spotify IDs help match recordings locally. Spotify gets a color per song without downloading artwork.
- **Check my Music library** can use timed lyrics embedded in Apple Music tracks when online matching fails.

## Building

You need macOS 14 or later and Swift 6.1 or later. The Command Line Tools are enough, and there are no dependencies.

```sh
git clone https://github.com/Leolty/lyridoodle.git
cd lyridoodle
scripts/build.sh          # makes build/Lyridoodle.app
scripts/test.sh           # plays whole songs, frame by frame, and looks for mistakes
```

## How it works

No video, no sprites, no game engine. Both animals are solid shapes in one Metal shader, with a skeleton inside, and everything you see is worked out from a single number: where the song is.

That’s why you can skip around as you like. Before a song starts, Lyridoodle decides who sings which line, where it goes, when to walk back and when there’s only time for a hop. Each frame just asks that plan. [CONTRIBUTING.md](CONTRIBUTING.md) shows where everything lives.

The [project page](https://leoii22.com/lyridoodle/) runs the same animals, with the same plan, in your browser.

## Credits

Designed and written by [Claude Opus 5.6](https://www.anthropic.com/claude-opus-5-6-and-sonnet-5-6) and [GPT-6.3 Astra](https://openai.com/index/introducing-gpt-6-3-astra/), directed by [Leolty](https://github.com/Leolty).

The lyrics come from the people behind [LRCLIB](https://lrclib.net) and [AMLL TTML DB](https://github.com/amll-dev/amll-ttml-db), who time songs by hand for everybody else. The typefaces that don’t come with macOS are under the [SIL Open Font License](App/Fonts/OFL.txt).

[MIT License](LICENSE)
