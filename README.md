# Touch Pet

[![Build](https://github.com/p6w5d99t8n-collab/Claude-Touch-bar-integration/actions/workflows/build.yml/badge.svg)](https://github.com/p6w5d99t8n-collab/Claude-Touch-bar-integration/actions/workflows/build.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-lightgrey.svg)

A small pixel pet for the MacBook Touch Bar that acts out what Claude is doing.

![The Touch Bar while Claude works on a project](docs/images/touch-bar.gif)

My MacBook Pro still has a Touch Bar, and the Claude desktop app leaves it empty. I wanted to see out of the corner of my eye whether Claude was still working or waiting for an answer, so now a pet lives there. The app speaks English, German, Spanish and French, and the name changes with the language: Touch Pet, Helfer, Mascota or Compagnon.

## What it shows

The pet changes with whatever Claude is doing. It hides behind a newspaper while Claude reads a file, puts on glasses and shakes a flask while tests run, and sees stars when a command fails. If there is nothing to do for a while it goes fishing or falls asleep. There are 74 of these:

![All 74 reactions](docs/images/reactions.png)

Next to the pet is the name of the project or chat, then the current step and how long Claude has been at it. If Claude works through a to-do list, there is a narrow column in between with one block per step. Green is done, orange is the one it is on, grey is still open.

On the right are two gauges. The first one shows how full the context is, with a white mark at the point where Claude Code compacts the chat automatically. That is usually at about 367k tokens. A chat that may use the full 1M has its mark further right, and with auto-compact off there is no mark at all. The second is your 5-hour limit and the time it resets. After the first hour an outline shows how far you will get if you keep going like this. If it won't last, the rest of the bar turns red.

When the limit is used up, the pet goes to sleep and a clock counts down until it resets, with numbers drawn in the same style as the pet. Then there is confetti.

![The limit will last, it won't last, it is used up, and it has reset](docs/images/limit.png)

Tap a gauge to see what is behind it. For the context that is one long bar with the messages, connected services, tools, system prompt and skills, and the space left until the chat gets compacted. For the limit it is how much went to this chat, its agents and everything else. The arrow takes you back to the pet. If you do nothing for 15 seconds it goes back by itself, and the edge of the arrow shows how much time is left.

![What you see after tapping the context and the limit](docs/images/breakdown.png)

The pet stands in a meadow, and the grass grows with the context. A new chat is bare ground. Flowers and butterflies turn up along the way, and by the time the chat gets compacted the meadow is in full bloom. Then it starts again from nothing.

![The meadow at four different context sizes](docs/images/meadow.png)

If you don't like grass, there are four other places: snow, the sea, space and a city at night. They fill up the same way, with deeper snow, more fish, more stars or more lit windows. The background can also be plain black. While Claude is in plan mode, you see a blueprint instead.

![Winter, underwater, space, the city at night and the blueprint](docs/images/backgrounds.png)

Turn on Ultracode and the pet grabs a guitar. While it's on, the background is purple, and it gets wilder the more agents are running.

![Ultracode being switched on](docs/images/ultracode.gif)

The little window beside the brightness and volume buttons shows them running. A few agents are one pet, and from ten on there are three racing each other. The rest of the time it shows your weekly limit as a cup of coffee that slowly empties, or an energy drink with Ultracode. You can pick a different picture:

![Seven ways to draw the weekly limit](docs/images/weekly-limit.png)

Tap that picture to see your week, with one bar for each day.

![One bar for each day of the week](docs/images/week.png)

The ✕ closes the wide bar. The pet then moves into the little window until you tap it.

## When Claude is done

If an answer took 20 seconds or longer, you see for a few seconds what came out of it: how many files and lines changed, how the last test run went and how much of the 5-hour limit it used. Whatever the app doesn't know is left out.

If a server that Claude started has been running for more than an hour, the bar mentions it while Claude is idle.

![The card after an answer, and a server that is still running](docs/images/done.png)

When Claude needs you and you are in another app, there is a soft sound. You can turn it off in the settings.

## Switching chats

Tap the text next to the pet to see your recent chats. Each one has its own pet, and the ones waiting for you come first. Tap a chat and it opens in Claude.

![Three chats, one of them waiting for permission](docs/images/chats.png)

Tapping the pet tickles it.

## Answering from the Touch Bar

![A question, a permission request and a command that is too long](docs/images/questions.png)

When Claude asks you to choose between options, they appear as buttons. You only get buttons if every answer fits in full. If the question is too long to sit next to them, you see it on its own first and then tap "Answer". Anything longer than that you answer in Claude.

If it needs permission to run a command, open a web page, search the web or read a file, the bar shows the full command or address. You have to keep your finger on "Hold to allow" for 0.7 seconds, so brushing against it does nothing. If the text is too long, has a line break or contains unusual characters, there is no allow button and you have to open the chat. File changes and connected services never get one, because the bar can't show what exactly would happen.

The dialog in Claude still works as usual, so you can answer there instead.

## Install

You need a MacBook Pro with a Touch Bar, the Claude desktop app and Xcode 15 or later. The app is built for macOS 13 and later, but I have only run it on a 16-inch from 2019 with macOS Tahoe26.

```sh
git clone https://github.com/p6w5d99t8n-collab/Claude-Touch-bar-integration.git
cd Claude-Touch-bar-integration
scripts/build.sh
scripts/install.sh
```

The install script copies the app to `~/Applications`, makes it start at login and adds its hooks to `~/.claude/settings.json`. It backs that file up first and leaves your own hooks alone.

`scripts/uninstall.sh` removes all of it. Only the backups of your settings stay, as `~/.claude/settings.json.before-touch-pet-…`.

Up to version 1.1 the app was called Touchbar-Tierchen. If you have that one, pull the new version and run both scripts again. Your settings are kept and the old app is removed.

## Settings

Click the pet in the menu bar and choose "Settings…". The strip at the top is a live copy of your Touch Bar, and hovering over a tile tries it out before you pick it. There are six styles. A new install starts with Pixel, while the pictures here show Classic. The "NEW" button plays the latest features on the Touch Bar one after another, with made-up numbers.

![The settings window](docs/images/settings.png)

The app starts in the language of your Mac, or in English if it doesn't speak that one. You can pick another language at the top of the settings, and the bar, the window and the menu switch right away.

![The bar in English, German, Spanish and French](docs/images/languages.png)

## How it works

Claude Code has hooks, which means it can run a program whenever something happens. Mine is a [small C program](Hook/touchpet-hook.c) that passes the event to the app through a Unix socket. The app then looks at the tool and the command and decides which reaction fits.

That part is guesswork. I had 300 real steps rated automatically and compared the ratings with what the app picked. 282 were right, but I had used half of those steps to fix mistakes. On the other half it was 134 out of 150. One thing it still gets wrong is ffmpeg, which often shows up as painting. The details are in [docs/accuracy.md](docs/accuracy.md).

The size of the context is read from the end of the chat's transcript. The app takes the token counts from there, the state of Claude's to-do list if the chat was already running when the app started, and whether a background task has ended. It keeps none of the text. To find the point where the chat gets compacted, it also looks at the settings files of Claude Code, one entry in `~/.claude.json` and the four environment variables that change it. For the limits it runs Claude Code's own `/usage` command in the background, anywhere from every 30 seconds to every 15 minutes, depending on how fast you are using them up. If the server refuses to answer, the app asks less often for an hour. You can change the interval or switch it off. The percentages of the last 50 minutes are saved in the app's own folder, so the forecast is still there after a restart. It also reads the last values the desktop app has saved.

The parts of the context are worked out from the length of what Claude Code notes in the transcript at the start of a chat. I compared one long chat with what the desktop app shows, and each part was within one percent. The parts of the limit are only an estimate. Anthropic publishes the total and nothing else, so the app weighs every answer in the transcripts by the list price of its model and splits the total accordingly. Whatever you use on your phone or on another computer is not in there. The bars for the days of the week are worked out the same way.

For the card after an answer the app counts along while Claude works. It remembers the paths of the changed files and a few numbers, not what is in them. Files that were changed by a shell command are sometimes missing. The test results are read from the output of the usual test programs, such as pytest, Jest, Cargo or XCTest.

The outline on the limit gauge assumes that you keep using Claude like in the last 40 minutes. I tried that on 86 past 5-hour windows, with the percentages estimated from the transcripts. When there was no red, the limit did last about nine times out of ten. When there was red, it ran out only about four times out of ten. So take red as a hint to slow down.

The app itself never connects to the internet and doesn't use or store your login. To find out whether a preview server is still running, it only checks if the port on your Mac is taken.

Only Claude Code reports what it's doing, so this works for the Code tab and not for normal chats. Sessions in a terminal go through the same hooks, but the bar is only visible while the desktop app is open, and I haven't really used it any other way.

## Known problems

- There is no public API for putting something on the Touch Bar while another app is in front. The app uses the same private one as [MTMR](https://github.com/Toxblh/MTMR) and [Pock](https://github.com/pock/pock), and a macOS update could break it.
- While Claude writes a long answer, Claude Code sends nothing. Until the text arrives, the bar says "thinking" and after 25 seconds "working out the next step".
- I have only seen some of the reactions in tests so far, such as the ones for being offline or having to log in again.

## Development

`scripts/test.sh` runs about 6,500 checks and saves the pictures it draws along the way in `build/images`. You don't need a Touch Bar for it. [CONTRIBUTING.md](CONTRIBUTING.md) lists what is in which file.

## Credits

The code that gets the app onto the Touch Bar comes from [lamddassds/claude-code-touchbar](https://github.com/lamddassds/claude-code-touchbar), and so does the way it finds Claude Code on your Mac. The idea of reading the chat titles from the desktop app came from [berni73/touchbar-claude-status](https://github.com/berni73/touchbar-claude-status). Both are under the MIT license, and their license texts are in [LICENSES](LICENSES).

This is a hobby project and not an Anthropic product. Claude and its mascot belong to Anthropic.

## License

[MIT](LICENSE)
