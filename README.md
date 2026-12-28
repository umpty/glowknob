<img src=".github/logo.svg" width="72" height="72" alt="">

# glowknob

Sets the resolution, refresh rate and brightness of every display from the menu bar of macOS.

Not released yet.

## Install and update

Needs macOS 15 or newer. Open the disk image and drag glowknob to Applications. To update, quit glowknob first and do the same.

The application is not signed with an Apple certificate. When the disk image was downloaded with a browser, macOS refuses the first start: open System Settings, Privacy & Security, and click Open Anyway.

## Usage

The face in the menu bar opens a menu with every display:

- The slider makes the picture darker, for every display on its own. At its left end 15 percent of the light is left, so that everything can still be found.
- **Resolution** has every size that macOS offers for the display, with the sharp ones first, also those that System Settings leaves out. **Not Sharp** has the others.
- **Refresh Rate** has those of the size in use. Another size keeps the refresh rate, or takes the next slower one.

A new one is shown first, and glowknob asks whether to keep it. Without an answer everything is as before after 15 seconds. Return and Escape do the same at once, and Command K keeps it. When glowknob is killed or hangs while it asks, the display goes back too: macOS itself takes the change back when the process that shows it ends.

The darkness of each display is remembered. It is gone as soon as glowknob ends, also when it is killed.

It asks for no permission and opens no network connection.

## Development

```sh
make check
make bundle
```

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
