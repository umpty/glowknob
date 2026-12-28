# Contributing

This project follows the [umpty handbook](https://github.com/umpty/handbook). Read `process.md` there before the first change.

```sh
make check
```

runs the lint, tests and audit of CI. `make fmt` formats. A change is ready when `make check` passes.

`make bundle` puts the application and a disk image into `dist`.

## Requirements

- macOS with Xcode, for the version of Swift in `.swift-version` or newer
- make, curl, git, jq and openssl
- `make setup` installs the remaining tools

## Views

The tests draw every window without showing it. To look at them:

```sh
mkdir -p /tmp/views && GLOWKNOB_PICTURES=/tmp/views swift test
```

## Tests

`make check` reads the displays of the Mac and changes none of them: the only display that a test names in a change does not exist.

`live/run.sh` installs the disk image, uses it and changes the display, so it only runs on a worker of GitHub, in `live.yml`. Its pictures are an artifact of the run.

The same script runs in the virtual Mac of the umpty night tools, on macOS 27 and 15, which has a display that can be changed and none that speaks DDC/CI:

```sh
macvm run --env GITHUB_ACTIONS=true --env RUNNER_TEMP=/tmp --out /tmp/live=/tmp/out . -- sh -c 'make bundle && live/run.sh dist/*.dmg /tmp/live'
```

Every way back from a dark or black display has a check there: ending by signal, by a kill, `--reset`, and a mode that nobody answers. What it cannot show is on the list below.

## On a real display

Not tried yet, because a worker has one display that does not exist:

1. Choose a sharp size that System Settings does not list, and wait 15 seconds without touching anything. The old size is back.
2. Choose it again, and press Command K. It stays after quitting glowknob, and after a restart.
3. Choose the highest refresh rate, and keep it. The menu of the display itself shows the same number.
4. With two displays, choose a size on the second one. The question is on that display, and the first one stays as it is.
5. Pull the cable out while the question is open, and connect it again. The old size is back.
6. Move the slider down, let the Mac sleep and wake it. The picture is as dark as before.
7. With HDR on, move the slider. The whole picture gets darker, or the slider does nothing: say which.
8. Open the menu. Brightness is where the menu of the display itself says, and Contrast, Volume and Input appear within a second when the display has them.
9. Move each slider. The menu of the display itself shows the same number.
10. Choose another input with something connected to it, and come back with the buttons of the display.
11. Do 8 and 9 at the HDMI port of the Mac, and through a dock.
12. With two displays of the same model, move the slider of each. The right one changes.
13. On a MacBook, move the slider of its own display. System Settings shows the same.
14. Turn on Brightness and volume keys and allow it. With the sound on a display, the volume keys change that of the display. The brightness keys change the display with the pointer.
15. With two displays, save the arrangement, turn on Put Back When Connected, pull one cable out, move the other display in System Settings, and connect the cable again. The arrangement is back.

## Deviations

- Coverage is 80 percent. The start of the application and everything that changes a real display cannot run in `make check`. The live tests cover what a virtual Mac has.
- There is no Xcode project and no App Sandbox. The reasons are in [docs/brief.md](docs/brief.md#deviations).
- `.github/platforms` has macOS only, because everything here builds on its frameworks.
