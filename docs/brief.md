# Brief

| Field | Value |
|---|---|
| Size | application |
| Blueprint | [desktop-app.md](https://github.com/umpty/handbook/blob/main/blueprints/desktop-app.md) |
| Stack | swift |
| Owner | ssl |

## Problem

macOS hides most of the sharp sizes of a display, and has no control at all for the light, the volume and the input of a display that is not made by Apple. The programs that add this can leave somebody with a black screen, and the most complete one has grown into hundreds of settings.

## Users

People who work on a Mac with a display of another maker.

## Prior art

| Tool | Used or read | Gets right | Gets wrong | We take |
|---|---|---|---|---|
| BetterDisplay 5.4 (paid for a part) | Read, its public pages, release notes and issues | Everything a display can do | Hundreds of settings. A large permission for the keys of the keyboard, or a change of the keyboard itself that macOS 27.3 answers with the wrong key | One slider for the light of the display and the shade below it |
| MonitorControl 4.4 (MIT) | Read, its source and its issues | Simple | Talks to displays while they wake up, and one of them then loses its microphone. No sizes | Which cable belongs to a display, as a question |
| Lunar 6 (MIT, paid for a part) | Read, its public pages | Follows the light of the room | Large | Nothing |
| displayplacer 1.4 (MIT) | Read, its source and its issues | A whole arrangement in one line | A mode that cannot be seen stays. A display that it turned off can stay off | One change for a whole arrangement |
| m1ddc 1.3 (MIT) | Read, its source and its issues | Small, checks each byte of an answer | Only a command | The displays that answer in their own way, as tests |

None of them was run: their use is to change a display, and the virtual Mac for the tests has none that can be talked to.

## What makes this one worth using

1. No mode can lock anybody out. A new one is shown by a process of its own, for that process only, and macOS takes it back when nobody says that it can be seen: after 15 seconds, and also when glowknob hangs, crashes or is killed.
2. It believes no answer. A mode, a curve or a value counts when it is read back, and a command goes only to a display that is certainly the right one.
3. It asks for no permission, changes nothing on the keyboard, and opens no network connection.

## Research

What macOS 27 lets a program do with System Integrity Protection on. "Described" is an interface that Apple documents, "hidden" one that it does not. The hidden ones are looked up while running, and what needs one is left out when it is gone.

| Wanted | Interface | Possible | How sure |
|---|---|---|---|
| Sizes that macOS hides | Described: `CGDisplayCopyAllDisplayModes` with `kCGDisplayShowDuplicateLowResolutionModes` | Yes, all that macOS made for the display | Read on a real display with 27.2 and in a virtual Mac with 27.3 |
| Sizes that macOS did not make | A file in `/Library/Displays`, or a virtual display with the real one as its mirror | Not here, see [Non goals](#non-goals) | Read |
| A mode that goes back by itself | Described: `kCGConfigureForAppOnly` | Yes. macOS takes it back when the process ends, also by signal 9 | Tried on 27.3 |
| Variable refresh rate | Hidden | The described list does not tell it from a fixed one | Read |
| Darker than the lowest light | Described: `CGSetDisplayTransferByTable`, or a window that lets clicks through | Yes. A change of mode undoes it, so it is done again | Tried on 27.3. What HDR makes of it needs a real display |
| Light, contrast, volume and input of a display | Hidden: `IOAVServiceWriteI2C` | Yes, for displays that speak DDC/CI | There on 27.2. Others use it on 27.3. Not tried by us |
| Light of a MacBook or an Apple display | Hidden: `DisplayServicesSetBrightness` | Yes | There on 27.2. Not tried by us |
| Shortcuts | Described: `RegisterEventHotKey` | Yes, without a permission | Tried on 27.3 |
| Turning a display off | Hidden: `SLSConfigureDisplayEnabled` | Left out. Others report displays that stay off | Read |

## Stack

Swift, because it runs on macOS only and is built on CoreGraphics and AppKit ([stack.md](https://github.com/umpty/handbook/blob/main/stack.md), step 1). No dependencies.

## Scope

In this order, each a slice that works by itself:

1. Size and refresh rate of each display.
2. Darker than the lowest light of the display.
3. Light, contrast, volume and input over the cable.
4. Shortcuts, and the brightness and volume keys of the keyboard.
5. Remembering the arrangement for each set of displays.
6. Making a display black while another one is used.
7. A way back from every dark display that needs no sight, see [architecture.md](architecture.md#threats).

## Non goals

- Sizes that macOS does not offer for a display. They need a file that only an administrator can write, or a display that does not exist with the real one as its mirror.
- Colour profiles, HDR, a virtual display, light sensors, a timetable.
- Displays on a Mac with an Intel processor over the cable. macOS 27 does not run there.
- A network, of any kind.

## Updates

Not released yet. The application comes as a disk image with every release. An update is the next disk image. The application does not look for one. Preferences stay where they are, see [architecture.md](architecture.md#data).

## Budgets

In [architecture.md](architecture.md#constraints).

## Entry points

In [architecture.md](architecture.md#threats).

## Deviations

- **No Xcode project.** Swift Package Manager builds the program, and `make bundle` puts it into an application, as the desktop skeleton does for Rust.
- **No App Sandbox.** The hidden functions for the cable do not work in it.
- **Coverage of 80 percent** instead of 90. The start of the application and everything that changes a real display cannot run in `make check`. The live tests cover what a virtual Mac has.
- **Unsigned.** There is no Apple developer membership, so the disk image is signed ad hoc and the README says how to open it.

## Done

- The live tests pass on macOS 15 and 27 with the packaged application. There is no virtual Mac with macOS 26 yet, so that system is left to the workers of GitHub.
- Every way back from a mode was tried with a process that is killed, one that hangs, and both.
- On a real display: the list in [CONTRIBUTING.md](../CONTRIBUTING.md#on-a-real-display) was gone through.
