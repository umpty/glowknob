<img src=".github/logo.svg" width="72" height="72" alt="">

# glowknob

Sets the resolution, refresh rate and brightness of every display from the menu bar of macOS.

Never tried on a real external display, nor on the light of a MacBook: the first trial is [below](#first-trial-on-a-real-display).

## Install and update

Needs macOS 15 or newer. Open the disk image of the [latest release](https://github.com/umpty/glowknob/releases/latest) and drag glowknob to Applications. To update, quit glowknob first and do the same.

The application is not signed with an Apple certificate. When the disk image was downloaded with a browser, macOS refuses the first start: open System Settings, Privacy & Security, and click Open Anyway.

## Usage

The face in the menu bar opens a menu with every display:

- **Brightness** is the first slider. It changes the light of the display itself, and its lowest quarter makes the picture darker than the display can. A display that takes no commands is dimmed over the whole slider. At its left end everything can still be found.
- Tab chooses a slider in the menu, and the arrow keys move it.
- **Contrast**, **Volume** and **Input** are there when the display has them. After a change of the input the picture of the Mac is gone from that display, and the buttons of the display bring it back too.
- **Resolution** has every size that macOS offers for the display, with the sharp ones first, also those that System Settings leaves out. **Not Sharp** has the others.
- **Refresh Rate** has those of the size in use. Another size keeps the refresh rate, or takes the next slower one.

A new one is shown first, and glowknob asks whether to keep it. Without an answer everything is as before after 15 seconds. Return and Escape do the same at once, and Command K keeps it. When glowknob is killed or hangs while it asks, the display goes back too: macOS itself takes the change back when the process that shows it ends.

The darkness of each display is remembered. It is gone as soon as glowknob ends, also when it is killed, and it is taken again at the next start, unless the end was not meant (a kill or a power cut) or Shift is held while glowknob starts.

Without the keys of the keyboard it needs no permission. It opens no network connection.

### When a display is too dark

Three things can make a display dark: the picture that glowknob darkens, a black window, and the light or contrast of the display itself.

- The slider never goes below 15 percent of the picture. The colours of another program stay: a warm profile is dimmed and given back as it was.
- A display that takes commands over its cable never gets less than 10 percent of its light or 30 percent of its contrast, rounded up, so a display with a range of 1 to 4 never gets 0. The light of a MacBook or an Apple display never gets less than 10 percent either. That light was never tried by the builders. A value outside the range that a display gave, and anything that was not read first, is not sent.
- The picture and the black windows go back when glowknob quits, is told to end by a signal, is killed, or when the user of the Mac changes, and stay back until that user comes back.
- A brightness or contrast that you chose stays, at quitting, restarting and updating. Only when glowknob lowered the light of a display so far that the picture can hardly be seen (below 15 percent) does it raise it to 15 percent at quitting, by Quit or by a signal to end, which takes less than two seconds. Nothing jumps back to an older value. After a kill, a power cut, a change of user or removing glowknob the light stays where it was; `--reset` brings it up.

Without seeing the screen:

- Type `/Applications/glowknob.app/Contents/MacOS/glowknob --reset` in Terminal. It kills glowknob with signal 9, also when it hangs, waits until it is gone, forgets how dark the displays were, gives the colour tables back, and brings the light and contrast of every display up to half at least when they were lower. It reads every value back after setting it, and ends with 0 only when each display is really up. It ends with 1 when glowknob did not go away, when a display said nothing, or when a display did not take the value, and then it names the display: use the buttons of the display itself. `killall -9 glowknob` is shorter to type blind and works when the application is gone; it brings the picture back, not the light of the display.
- Hold Shift while glowknob starts: what was remembered is not taken. This was tried with a stand-in only.
- After a kill or a power cut nothing is taken again by itself.
- A black display ends with a click on it, with quitting glowknob, or with `--reset`.
- After a change of input the picture of the Mac is gone from that display, and only the buttons of the display bring it back.

To remove glowknob, run `--reset` first, quit it, move it to the bin, and `defaults delete io.github.umpty.glowknob` takes its preferences.

### First trial on a real display

The safest way, with one screen that always stays readable:

1. Use one external display next to the open MacBook, not two equal displays.
2. Write down the brightness and contrast that the menu of the display itself shows, and find its buttons.
3. On the MacBook open Terminal and type `/Applications/glowknob.app/Contents/MacOS/glowknob --reset` without sending it.
4. Open the menu of glowknob and touch nothing: Brightness is what the display says.
5. Move Brightness to half, then to the left end, and compare with the display each time. Then send the line in Terminal and look again.
6. Then Contrast, then a size, waiting 15 seconds without answering.
7. Leave Input alone: only the buttons of the display bring it back.
8. The slider of the MacBook itself last, with its brightness keys at hand.

When a value looks wrong at any step:

1. Stop and move nothing more.
2. Choose Quit glowknob, send the `--reset` line, and set what is left with the buttons of the display, or with the brightness keys of the MacBook.

### Several displays

**Black** makes one display black while you work on another, until you choose it again or click on the black. The display stays on. One display always stays as it is.

**Arrangement** saves how the displays lie and which sizes they have, one for each set of displays, and puts it back. With **Put Back When Connected** that happens by itself three seconds after the same displays are together again. When a size changes with it, glowknob asks as always. Displays that mirror each other are left as they are.

### Keys

Settings has a shortcut for **Brighter**, **Darker**, **Louder** and **Quieter**. The first two are for the display with the pointer, the others for the display that the sound goes to.

**Brightness and volume keys** listens to those of the keyboard too. macOS asks for a permission for it, Input Monitoring. glowknob looks at these keys only, takes none away from macOS and changes nothing on the keyboard. The volume keys work when the sound goes to a display and macOS cannot change its volume.

### Commands to a display

A display of another maker takes commands over its cable, with DDC/CI. Many have to be told in their own menu to allow it. glowknob asks a display when you open the menu, press a shortcut or run `--reset`, and never before, because some fail when they are asked while they wake up. It sends at most five values a second, because some displays keep each one in memory that wears out.

Never tried on a real external display, because the virtual Mac that runs the tests has none and a display of this kind answers nothing there: every command over the cable (reading, writing, the floors above, `--reset` on a display that was left dark by its own light), the HDMI port of a Mac, docks, HDR, waking up, pulling out the cable, whether Shift at the start works while logging in, the change of user, and the light of a MacBook or an Apple display (reading, the floor, giving it back at quitting). What the virtual Mac did show, on macOS 27 and 15, is listed in [CONTRIBUTING.md](CONTRIBUTING.md#tests). The unit tests use a display that is made up and answers as a display could, also wrongly.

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
