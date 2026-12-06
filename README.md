# VoodooLights

A [Processing](https://processing.org) homage to the classic *Voodoo Lights* screensaver: glowing neon strands swoop through 3D space, leaving long fading trails that blend additively, with optional four-way kaleidoscope mirroring, while the viewpoint swoops around the scene, flying through a streaming starfield.

![screenshot](docs/screenshot.png)

## Run

Open `VoodooLights/VoodooLights.pde` in Processing 4 and press Run, or:

```sh
/Applications/Processing.app/Contents/MacOS/Processing cli --sketch="$PWD/VoodooLights" --run
```

Runs full screen.

## Keys

| Key   | Action                          |
|-------|---------------------------------|
| Space | New random pattern              |
| m     | Toggle kaleidoscope mirroring   |
| + / - | More / fewer strands (1–16)     |
| s     | Save a screenshot               |
| Esc   | Quit                            |
