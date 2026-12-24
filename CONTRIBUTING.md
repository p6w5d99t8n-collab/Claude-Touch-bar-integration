# Contributing

Bug reports are welcome, especially when the bar shows the wrong thing. It helps to know which command or tool Claude was using at that moment.

If you want to change something bigger, open an issue first so we can talk about it.

## Finding your way around

| | |
|---|---|
| `Hook/touchpet-hook.c` | the program Claude Code starts for every hook |
| `Sources/HookServer.swift` | receives the events |
| `Sources/Classify.swift` | turns a tool or command into a reaction |
| `Sources/Store.swift` | keeps track of every chat and decides which one is shown |
| `Sources/Reaction.swift` | the list of reactions |
| `Sources/Language.swift` | picks the language and lists every text the app needs |
| `Sources/TextEnglish.swift`, `TextGerman.swift`, `TextSpanish.swift`, `TextFrench.swift` | the texts themselves |
| `Sources/Pen.swift`, `Mascot.swift` | the six drawing styles and all the scenes |
| `Sources/BarView.swift` | the wide bar and the small window |
| `Sources/Meadow.swift`, `Worlds.swift`, `Ultracode.swift` | the backgrounds |
| `Sources/Digits.swift` | the numbers that count down until the limit resets |
| `Sources/TrayArt.swift` | the racing agents and the pictures for the weekly limit |
| `Sources/Usage.swift` | context and limits |
| `Sources/Breakdown.swift` | what the context and the 5-hour limit are made of |
| `Sources/Chats.swift` | the list of chats and the steps of Claude's to-do list |
| `Sources/Finish.swift` | what came out of an answer, including the test results |
| `Sources/Review.swift` | the days of the week |
| `Sources/Servers.swift` | servers that Claude started and that are still running |
| `Sources/Chime.swift` | when the sound plays |
| `Sources/DeskStore.swift` | reads chat titles from the desktop app |
| `Sources/WorkflowLog.swift` | counts running agents |
| `Sources/SettingsWindow.swift` | the settings window |
| `Sources/Tour.swift` | plays the latest features one after another |
| `Sources/PrivateTouchBar.swift` | Apple's private Touch Bar interface |
| `Sources/main.swift` | starts the app, sets up the bar and the menu, and updates what is shown |

The comments in the code and the messages of the tests are in German. Pull requests in English are fine.

## Fixing or adding a language

If something sounds wrong in your language, change it in its `Text….swift` file and run the tests. They measure every text, because there is very little room on the Touch Bar.

For a new language, add it to the list at the top of `Sources/Language.swift` and copy `TextEnglish.swift`. The app won't build until every text is there. If Claude describes its commands in that language too, add the verbs to the lists in `Sources/Classify.swift`.

## Before you open a pull request

Run `scripts/test.sh`. It takes about two minutes and has to end with "Alle … Prüfungen bestanden" (all checks passed). If you fixed a wrong reaction, add the command to the `commands` list in `Tests/Tests.swift` so it stays fixed.

To try your version on the Touch Bar, run `scripts/build.sh` and then `scripts/install.sh`.
