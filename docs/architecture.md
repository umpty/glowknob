# Architecture

## Context

glowknob is a menu bar application. It reads and changes the displays through CoreGraphics. It opens no network connection. The live tests look for one.

## Components

| Component | Responsible for | May depend on |
|---|---|---|
| `GlowknobCore` | Values and rules: which modes there are to choose from, `Trial`, which shows a change and takes it back, and `Switcher`, which starts it and asks. `Lights` keeps the slider of each display, and `Shade` makes a picture darker. `Controls` talks to the displays through `Conversation`, in the bytes of `Commands`. No windows and nothing of macOS | Foundation |
| `GlowknobInterface` | The menu, the question and the mark, and `Application`, which connects the parts. Reaches the system only through protocols | `GlowknobCore`, AppKit |
| `GlowknobSystem` | The real displays, and the process that changes them | `GlowknobCore`, `GlowknobInterface`, CoreGraphics |
| `GlowknobApp` | The symbol in the menu bar, and the start | All |

## Concurrency

The main actor owns all state. Nothing polls: macOS tells when a display comes, goes or changes. A change of a display happens in a process of its own, which has one thread, waits for one answer and ends.

## Data

| What | Where | Format |
|---|---|---|
| The share of the light of each display | The defaults of `io.github.umpty.glowknob`, `light` | A number for each display, by the key that macOS gives it. One that makes no sense is left out |
| Shortcuts and the keys of the keyboard | The same, `shortcut.` with a name, and `usesKeyboardKeys` | One key for each. One that cannot be read falls back alone |
| Arrangements | The same, `arrangements` and `putsBack` | JSON, one for each set of displays, the last 50 |

## Flows

**A mode.** The application starts itself once more, with the change as a word of the command, and a pipe to it. That process makes the change "for this application only", reads back whether the display shows it, and says so. Only then the question appears, on that display. `keep` through the pipe makes the change last. Everything else takes it back: another word, the end of the pipe, and 15 seconds of silence, by the clock of the process and not by that of the application.

| What goes wrong | What takes the mode back |
|---|---|
| Nobody can see anything | The clock of the process |
| The application crashes, is killed or quits | The end of the pipe |
| The application hangs | The clock of the process |
| The process crashes or is killed | macOS, because the change was only for that process |
| The process hangs | The application, which ends it 20 seconds after the time for the answer |
| Both are killed | macOS |

**Back.** The process puts every display as it was in one change, and reads it back too. When that fails, the menu says that macOS chose something else.

**A command.** `Controls` asks a display for its light, contrast, volume and input when the menu opens. What it does not have is not asked for again, and what it does not answer is not shown. An answer counts when each byte that is known is right. While a value is on its way only the last one that is wanted is kept, and 200 milliseconds lie between two.

**Which cable.** macOS names the display controller in the place of a display and in that of its cable. Only one cable with the same name is used, or the only one there is with the only display. In every other case there are no commands: one to the wrong display is worse.

**Darker.** `Shade` reads the curves of the display, which hold its colour profile, and sets them again with each value multiplied. It keeps the ones it found, so that a second change does not add up, and takes new ones for them when a profile or a mode changed them. Then it reads them back. Where the display does not have them, a black window that lets every click through lies over it instead. macOS drops both when the application ends. A change of a mode and waking up undo the curves, so they are set again after each. A drag sets them at most 20 times a second.

## Threats

| Asset | Entry point | Trust boundary | Threat | Defence |
|---|---|---|---|---|
| The picture on the display | A mode | macOS lists modes that a display or its cable cannot show | Nobody can see how to go back | The table above |
| The person who reads the menu | The name of a display | A display chooses its own name | Line breaks, invisible or reversing characters, endless names | They are taken out, and a name is cut at 48 characters |
| The picture on the display | The stored share | Another program of the same user can write it | A black display after each start | Values below 15 percent are not taken |
| The person at the display | The answers over the cable | A display, or something that says it is one | A value that makes the application fail | An answer has a fixed length, and every byte is checked |
| What somebody types | Listening to the keyboard | macOS shows a listener every key | Something typed is kept or shown | Off by default. A key that is not one of eight is dropped where it arrives, and none is stored or logged |
| The person at the Mac | Black | Displays come and go | Everything is black | One display always stays, and the black ends when that one goes, or with the application |
| The picture on the display | A value to a display | A display says what it has, and can show nothing at its lowest | A display that nobody can read | A display gets no less than 10 percent of its light and 30 percent of its contrast. A value outside the range that it gave is no answer. Only what was read is written |
| The person at the display | A kill, a power cut, a change of user, removing the application | What was made dark outlives the person who made it | A dark display and nobody who can see | macOS takes the curves and windows back when the process ends. A signal ends it cleanly. A change of user gives everything back until that user returns. A mark of the start of the Mac and the process tells a cut end, after which nothing dark is taken again. `--reset` and Shift at the start need no sight |
| The displays | The words of the command | Every program of the same user | A change that does not go back | The words are read into values with limits. A mode without a question is refused |

Out of scope: a program that already runs as the same user, which can change the displays by itself.

## Constraints

macOS 15, 26 and 27, on Apple silicon and Intel. The live tests run on Apple silicon.

| Budget | Target | Measured by |
|---|---|---|
| Processor when idle for 60 s | under 0.05 s | `live/run.sh` |
| Memory | under 40 MB | `live/run.sh` |
| Disk image | under 3 MB | `make bundle` |

## Design tokens

The menu is one of the system, so its sizes and colours are too. `Sources/GlowknobInterface/Theme.swift` has the rest.
