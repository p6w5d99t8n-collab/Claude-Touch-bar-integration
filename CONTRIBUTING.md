# Contributing

Bug reports are welcome, especially when the bar shows the wrong thing. It helps to know which command or tool Claude was using at that moment.

If you want to change something bigger, open an issue first so we can talk about it.

## Finding your way around

| | |
|---|---|
| `Hook/tierchen-hook.c` | the program Claude Code starts for every hook |
| `Sources/HookServer.swift` | receives the events |
| `Sources/Classify.swift` | turns a tool or command into a reaction |
| `Sources/Store.swift` | keeps track of every chat and decides which one is shown |
| `Sources/Reaction.swift` | the list of reactions and their words |
| `Sources/Pen.swift`, `Mascot.swift` | the six drawing styles and all the scenes |
| `Sources/BarView.swift` | the wide bar and the small window |
| `Sources/Meadow.swift`, `Ultracode.swift` | the two backgrounds |
| `Sources/TrayArt.swift` | the racing agents and the pictures for the weekly limit |
| `Sources/Usage.swift` | context and limits |
| `Sources/DeskStore.swift` | reads chat titles from the desktop app |
| `Sources/WorkflowLog.swift` | counts running agents |
| `Sources/SettingsWindow.swift` | the settings window |
| `Sources/PrivateTouchBar.swift` | Apple's private Touch Bar interface |
| `Sources/main.swift` | starts the app, sets up the bar and the menu, and updates what is shown |

Comments and the text in the app are in German. Pull requests in English are fine.

## Before you open a pull request

Run `scripts/test.sh`. It takes about two minutes and has to end with "Alle … Prüfungen bestanden" (all checks passed). If you fixed a wrong reaction, add the command to the `commands` list in `Tests/Tests.swift` so it stays fixed.

To try your version on the Touch Bar, run `scripts/build.sh` and then `scripts/install.sh`.
