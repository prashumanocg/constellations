# Constellations

![Lyrics drawn as stars joined by lines](screenshot.png)

Constellations draws the lyrics of the song you're playing in Spotify, Apple Music or YouTube Music as stars on your Mac desktop, one word at a time. Each word gets its own star, lines join them up, and a comet flies to the next one. You can also turn on an edge glow, on the desktop or above all apps: still or rotating, pulsing with the beat, in one colour or many, carrying a traveller such as a sunflower, a laburnum, a racing car, a red guitar or a simple shape. If you let it listen to the audio, words sung on a beat drop grow bigger.

You can pick the background, star colour and line style, and shift the timing if the words run early or late, for everything in Settings or for one song from the menu bar. Words can be bigger or smaller, in one of nine typefaces, and Tamil, Hindi, Japanese and other scripts can be shown in English letters.

## Download

**[Download for Mac](https://github.com/prashumanocg/constellations/releases/latest/download/Constellations.dmg)** (Apple silicon and Intel)

You need macOS 14 or later (14.2 for beat drops), plus Spotify or Apple Music on the Mac, or YouTube Music in a browser.

1. Open the `.dmg` and drag Constellations into Applications.
2. Open Constellations. macOS will say it can't verify the app, because it isn't signed with a paid Apple certificate. Click Done.
3. Go to System Settings, then Privacy & Security, scroll down and click **Open Anyway**.

You only do this once per version.

Already have it? Quit Constellations from the menu bar, then drag the new version into Applications and choose Replace.

## Build it yourself

This avoids the warning. You need Apple's command line tools (`xcode-select --install`), then:

```bash
git clone https://github.com/prashumanocg/constellations.git
cd constellations
./build.sh
open /Applications/Constellations.app
```

## First run

Press Connect on the welcome screen and play a song. For Spotify, macOS will ask whether Constellations may control it; it needs that to read the song and playback position. Apple Music and YouTube Music need no permission.

Beat drops are optional. Turning them on makes macOS ask for audio recording permission. The app only measures how loud the bass is and saves nothing.

After an update, macOS may ask for both permissions again.

## Using it

The sky sits on your desktop, behind your windows, and hides when nothing is playing. Settings and Quit are under the sparkle icon in the menu bar.

Some songs only have timing for whole lines. The app estimates the word timing for those and says so under the song name, so expect them to be less exact.

It draws on the main screen. With more than one, pick another or all of them in Settings or the menu.

If the lyrics are wrong, choose another version or load your own `.lrc` file under **Wrong lyrics?** in the menu. The choice is remembered for that song. Play a song three times running and the app offers to save its words to a file.

Shortcuts, from any app, with Control, Option and Command held: `S` hides the sky, `G` toggles the edge glow, `[` delays the words and `]` hurries them.

## Apple Music and YouTube Music

Both are new in 1.1.0 and haven't been tested end to end yet, so please [open an issue](https://github.com/prashumanocg/constellations/issues) if lyrics don't show up or run out of time.

They're read from macOS's Now Playing info using [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter). It relies on something Apple doesn't officially support, so a macOS update could break it. In a browser, only songs with an album name are picked up. That skips ordinary videos, and may also skip some YouTube Music videos.

## Uninstall

Turn off "Open at login" in Settings, quit the app, and drag it from Applications to the Trash. Saved lyrics are in `~/Library/Application Support/Constellations`.

## Privacy

To find lyrics, the app sends the song and artist name to [LRCLIB](https://lrclib.net). Spotify album art is downloaded from Spotify; other artwork comes from your Mac. There is no account and no tracking. Once a day it asks GitHub whether there is a newer release. Lyrics are kept in `~/Library/Application Support/Constellations` so replays are instant and work offline.

## Licence

Copyright (c) 2026 prashumanocg. All rights reserved. You're welcome to download, build and use it yourself, but not to redistribute or release it. See [LICENSE](LICENSE).

Constellations isn't affiliated with Spotify, Apple or Google.

Includes mediaremote-adapter by Jonas van den Berg and contributors, under the [BSD 3-Clause licence](Vendor/mediaremote-adapter/LICENSE).
