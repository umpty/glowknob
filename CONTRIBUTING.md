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

The same script runs in the virtual Mac of the umpty night tools, on macOS 27 and 15:

```sh
macvm run --env GITHUB_ACTIONS=true --env RUNNER_TEMP=/tmp --out /tmp/live=/tmp/out . -- sh -c 'make bundle && live/run.sh dist/*.dmg /tmp/live'
```

## Deviations

- Coverage is 80 percent. The start of the application and everything that changes a real display cannot run in `make check`.
- There is no Xcode project and no App Sandbox. The reasons are in [docs/brief.md](docs/brief.md#deviations).
- `.github/platforms` has macOS only, because everything here builds on its frameworks.
