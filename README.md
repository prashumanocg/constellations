# Constellations

Constellations draws the lyrics of the song you're playing in Spotify as stars on your Mac desktop, one word at a time. Each word gets its own star, lines join them up, and a comet flies to the next one. If you let it listen to the audio, words sung on a beat drop grow bigger.

You can pick the background, star colour and line style, and shift the timing if the words run early or late.

## What you need

- A Mac with macOS 14 or later (beat drops need 14.2)
- The Spotify desktop app
- Apple's command line tools

## Install

If you don't have the command line tools yet:

```bash
xcode-select --install
```

Then:

```bash
git clone https://github.com/prashumanocg/constellations.git
cd constellations
./build.sh
open /Applications/Constellations.app
```

`build.sh` compiles the app on your Mac and puts it in Applications. To update later, run `git pull` and `./build.sh` again.

## First run

The welcome screen asks you to connect Spotify. macOS will ask whether Constellations may control Spotify; it needs that to read the song and playback position.

Beat drops are optional. Turning them on makes macOS ask for audio recording permission. The app only measures how loud the bass is and saves nothing.

After a rebuild, macOS may ask for both permissions again.

## Using it

The sky sits on your desktop, behind your windows, and hides when nothing is playing. Settings and Quit are under the sparkle icon in the menu bar.

Some songs only have timing for whole lines. The app estimates the word timing for those and says so under the song name, so expect them to be less exact.

It currently draws on the main screen only.

## Uninstall

Turn off "Open at login" in Settings, quit the app, and drag it from Applications to the Trash.

## Privacy

To find lyrics, the app sends the song and artist name to [LRCLIB](https://lrclib.net). Album art is downloaded from Spotify. There is no account and no tracking.

## Licence

Copyright (c) 2026 prashumanocg. All rights reserved. You're welcome to build and use it yourself, but not to redistribute or release it. See [LICENSE](LICENSE).

Constellations isn't affiliated with Spotify.
