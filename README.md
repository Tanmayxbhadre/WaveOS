# WaveOS

WaveOS includes a watch OS simulator and a Bluetooth companion for the boAt Wave Neo Plus (WA36V1). The virtual ARM target is experimental. Do not flash it onto the watch.

## Run locally

- [Core](Core/README.md) contains the C event loop, Grid renderer and simulator. Run `sh Core/build.sh` then open `Core/WaveOS.html`.
- [Companion](Companion/README.md) contains the SwiftUI Mac app. Replace XXXX with your watch suffix in the commands below. The pairing name stays local.
- [WaveLink](Tools/WaveLink.swift) is the optional Terminal connection test.

```sh
defaults write local.waveos.WaveOS WaveOSTarget -string NEOPLUS_XXXX
zsh Companion/Build.command
# After disconnecting the app, optionally test the CLI
WAVEOS_TARGET=NEOPLUS_XXXX swift Tools/WaveLink.swift
```

## Publish a version

After tests and a reviewed commit on main, run `./release.sh core 0.3` or `./release.sh companion 0.4` with the new version number. The script pushes main and the component tag together and verifies both on GitHub.

## First Light

Open [Collection.html](Companion/Collection.html) offline to preview Sahyadri, Pit Lane, Ink, Transit, Eclipse and Tide. Companion 0.5 includes the gallery and Core 0.3 lets you use all six in the simulator. Physical watch uploads remain unsupported. Run `node Companion/collection.test.js` after building Core.
