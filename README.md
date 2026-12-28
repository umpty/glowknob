<img src=".github/logo.svg" width="72" height="72" alt="">

# glowknob

Sets the resolution, refresh rate and brightness of every display from the menu bar of macOS.

Not released yet.

## Install and update

Needs macOS 15 or newer. Open the disk image and drag glowknob to Applications. To update, quit glowknob first and do the same.

The application is not signed with an Apple certificate. When the disk image was downloaded with a browser, macOS refuses the first start: open System Settings, Privacy & Security, and click Open Anyway.

## Usage

The face in the menu bar opens a menu with every display:

- **Brightness** is the first slider. It changes the light of the display itself, and its last quarter makes the picture darker than the display can. A display that takes no commands is dimmed over the whole slider. At its left end everything can still be found.
- **Contrast**, **Volume** and **Input** are there when the display has them. After a change of the input the picture of the Mac is gone from that display, and the buttons of the display bring it back too.
- **Resolution** has every size that macOS offers for the display, with the sharp ones first, also those that System Settings leaves out. **Not Sharp** has the others.
- **Refresh Rate** has those of the size in use. Another size keeps the refresh rate, or takes the next slower one.

A new one is shown first, and glowknob asks whether to keep it. Without an answer everything is as before after 15 seconds. Return and Escape do the same at once, and Command K keeps it. When glowknob is killed or hangs while it asks, the display goes back too: macOS itself takes the change back when the process that shows it ends.

The darkness of each display is remembered. It is gone as soon as glowknob ends, also when it is killed.

Without the keys of the keyboard it needs no permission. It opens no network connection.

### Several displays

**Black** makes one display black while you work on another, until you choose it again or click on the black. The display stays on. One display always stays as it is.

**Arrangement** saves how the displays lie and which sizes they have, one for each set of displays, and puts it back. With **Put Back When Connected** that happens by itself three seconds after the same displays are together again. When a size changes with it, glowknob asks as always. Displays that mirror each other are left as they are.

### Keys

Settings has a shortcut for **Brighter**, **Darker**, **Louder** and **Quieter**. The first two are for the display with the pointer, the others for the display that the sound goes to.

**Brightness and volume keys** listens to those of the keyboard too. macOS asks for a permission for it, Input Monitoring. glowknob looks at these keys only, takes none away from macOS and changes nothing on the keyboard. The volume keys work when the sound goes to a display and macOS cannot change its volume.

### Commands to a display

A display of another maker takes commands over its cable, with DDC/CI. Many have to be told in their own menu to allow it. glowknob asks a display when you open the menu, or press a shortcut, and never before, because some fail when they are asked while they wake up. It sends at most five values a second, because some displays keep each one in memory that wears out.

Not tested yet on a real display: every command, the HDMI port of a Mac, HDR, and waking up.

macOS has no described way for this, so three hidden ones are used. Each is looked up while glowknob runs, and without it the rest works:

| Hidden function | Used for | Without it |
|---|---|---|
| `IOAVServiceWriteI2C` and those next to it | Commands to a display, on a Mac with Apple silicon | The slider dims the picture |
| `CoreDisplay_DisplayCreateInfoDictionary` | Which cable belongs to which display | No commands are sent |
| `DisplayServicesSetBrightness` and those next to it | The light of a MacBook and of the displays of Apple | The slider dims the picture |

## Configuration

In Settings: opening at login, the shortcuts, and the keys of the keyboard.

## Development

```sh
make check
make bundle
```

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
