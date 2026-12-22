# Constellations

![Lyrics drawn as stars joined by lines](screenshot.png)

Constellations draws the lyrics of the song you're playing in Spotify, Apple Music or YouTube Music as stars on your Mac desktop, one word at a time. Each word gets its own star, lines join them up, and a comet flies to the next one. If you let it listen to the audio, words sung on a beat drop grow bigger.

You can pick the background, star colour and line style, and shift the timing if the words run early or late.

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

It currently draws on the main screen only.

## Apple Music and YouTube Music

Both are new in 1.1.0 and haven't been tested end to end yet, so please [open an issue](https://github.com/prashumanocg/constellations/issues) if lyrics don't show up or run out of time.

They're read from macOS's Now Playing info using [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter). It relies on something Apple doesn't officially support, so a macOS update could break it. In a browser, only songs with an album name are picked up. That skips ordinary videos, and may also skip some YouTube Music videos.

## Uninstall

Turn off "Open at login" in Settings, quit the app, and drag it from Applications to the Trash.

## Privacy

To find lyrics, the app sends the song and artist name to [LRCLIB](https://lrclib.net). Spotify album art is downloaded from Spotify; other artwork comes from your Mac. There is no account and no tracking.

## Licence

Copyright (c) 2026 prashumanocg. All rights reserved. You're welcome to download, build and use it yourself, but not to redistribute or release it. See [LICENSE](LICENSE).

Constellations isn't affiliated with Spotify, Apple or Google.

Includes mediaremote-adapter by Jonas van den Berg and contributors, under the [BSD 3-Clause licence](Vendor/mediaremote-adapter/LICENSE).
