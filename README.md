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

The darkness of each display is remembered. It is gone as soon as glowknob ends, also when it is killed, and it is taken again at the next start, unless the end was not meant (a kill or a power cut) or Shift is held while glowknob starts.

Without the keys of the keyboard it needs no permission. It opens no network connection.

### When a display is too dark

The slider never goes below 15 percent of the light, never sends a display that takes commands over its cable less than 10 percent of its light or 30 percent of its contrast, and takes nothing from one that says a value outside its own range. Everything that glowknob made dark goes back when it quits, is quit by a signal (end, hangup, interrupt), is killed, or when the user of the Mac changes, and it stays back until that user comes back.

Without seeing the screen:

- Type `/Applications/glowknob.app/Contents/MacOS/glowknob --reset` in Terminal. It ends glowknob, forgets how dark the displays were, gives the colour tables back, and brings the light and contrast of every display up to half at least when they were lower. It ends with 0 when done and with 1 when a running glowknob did not end.
- Hold Shift while glowknob starts: what was remembered is not taken.
- After a kill or a power cut nothing is taken again by itself.
- A black display ends with a click on it, or with quitting glowknob.
- After a change of input the picture of the Mac is gone from that display, and only the buttons of the display bring it back.

### Several displays

**Black** makes one display black while you work on another, until you choose it again or click on the black. The display stays on. One display always stays as it is.

**Arrangement** saves how the displays lie and which sizes they have, one for each set of displays, and puts it back. With **Put Back When Connected** that happens by itself three seconds after the same displays are together again. When a size changes with it, glowknob asks as always. Displays that mirror each other are left as they are.

### Keys

Settings has a shortcut for **Brighter**, **Darker**, **Louder** and **Quieter**. The first two are for the display with the pointer, the others for the display that the sound goes to.

**Brightness and volume keys** listens to those of the keyboard too. macOS asks for a permission for it, Input Monitoring. glowknob looks at these keys only, takes none away from macOS and changes nothing on the keyboard. The volume keys work when the sound goes to a display and macOS cannot change its volume.

### Commands to a display

A display of another maker takes commands over its cable, with DDC/CI. Many have to be told in their own menu to allow it. glowknob asks a display when you open the menu, or press a shortcut, and never before, because some fail when they are asked while they wake up. It sends at most five values a second, because some displays keep each one in memory that wears out.

Never tried on a real external display, because the virtual Mac that runs the tests has none and a display of this kind answers nothing there: every command over the cable (reading, writing, the floors above, `--reset` on a display that was left dark by its own light), the HDMI port of a Mac, docks, HDR, waking up, pulling out the cable, and whether Shift at the start works while logging in. What the virtual Mac did show, on macOS 27 and 15, is listed in [CONTRIBUTING.md](CONTRIBUTING.md#tests). The unit tests use a display that is made up and answers as a display could, also wrongly.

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
