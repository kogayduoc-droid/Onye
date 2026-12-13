# Onye iOS

Onye is a native iOS music app in development, ported from [Mochy Music](https://github.com/realidkroo/Mochy-Music) by realidkroo. It supports music libraries, playlists, and playback; some features are still being developed.

## Requirements

- iOS 16 or later
- macOS, Xcode, and XcodeGen to build

## Build

```sh
cd ios-onye
xcodegen generate
open Onye.xcodeproj
```

Select the **Onye** scheme to run in the Simulator. Installing on an iPhone requires appropriate app signing.

## Credits and license

Thanks to Mochy Music, ViviMusic, Metrolist, and the projects in the [original credits](../README.md). Onye is free and has no paid feature gates.

[GPL-3.0](LICENSE)
