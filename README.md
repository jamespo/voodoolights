# VoodooLights

A [Processing](https://processing.org) homage to the classic *Voodoo Lights* screensaver: glowing neon strands swoop through 3D space, leaving long fading trails that blend additively, with optional four-way kaleidoscope mirroring, while the viewpoint swoops around the scene, flying through a streaming starfield.

![screenshot](docs/screenshot.png)

## Download

Prebuilt, self-contained binaries for macOS (Apple Silicon), Windows and Linux are on the
[Releases page](https://github.com/jamespo/voodoolights/releases) — no Java or Processing needed.
The macOS app is unsigned: right-click → Open the first time.

Releases are built by [`.github/workflows/release.yml`](.github/workflows/release.yml) whenever a `v*` tag is pushed.

## Run from source

Open `VoodooLights/VoodooLights.pde` in Processing 4 and press Run, or:

```sh
/Applications/Processing.app/Contents/MacOS/Processing cli --sketch="$PWD/VoodooLights" --run
```

Runs full screen. A glowing "Voodoo Lights (tribute)" title fades in for the first 10 seconds; set `SHOW_TITLE = false` in the sketch to turn it off.

## Keys

| Key   | Action                          |
|-------|---------------------------------|
| Space | New random pattern              |
| m     | Toggle kaleidoscope mirroring   |
| + / - | More / fewer strands (1–16)     |
| t     | Show the title again            |
| s     | Save a screenshot               |
| Esc   | Quit                            |
