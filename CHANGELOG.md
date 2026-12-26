# Changelog

## 1.5.2 (26 December 2026)

- The app now notices when a chat may use the full 1M context. That is the case when you continue a chat that is already past 400k tokens. The mark, the free space and the background all follow.
- Auto-compact settings given when Claude Code starts (`DISABLE_AUTO_COMPACT`, `CLAUDE_CODE_AUTO_COMPACT_WINDOW` and two others) are taken into account.

## 1.5.1 (24 December 2026)

- The numbers that count down until the limit resets are drawn in the style of the pet, so with Classic they are made of blocks.
- The limits are checked more often when you use them up quickly, down to every 30 seconds. You can also pick 30 seconds as a fixed interval.

## 1.5 (24 December 2026)

- Four new backgrounds: winter, underwater, space and the city at night. Like the meadow, they fill up as the context does.
- In plan mode a blueprint lies behind the pet.
- After an answer that took 20 seconds or more, a card shows for a few seconds what came out of it: files, lines, tests and how much of the 5-hour limit it used.
- Tapping the small weekly window shows a bar for each day of the week. The bars are an estimate from the logs on this Mac.
- A server that Claude started more than an hour ago is mentioned next to the text once Claude is done.
- A soft sound plays when Claude needs you and you are in another app. You can turn it off in the settings.
- The "NEW" button in the settings now plays these features.

## 1.4 (23 December 2026)

- A column next to the pet shows the steps of Claude's to-do list.
- An outline on the 5-hour gauge shows how far the limit will get you. If it won't last, the rest of the bar turns red.
- Tapping the text shows your recent chats. Tap one to open it in Claude. Before, tapping the text opened the current chat.
- When the 5-hour limit is used up, the pet sleeps and a clock counts down until it resets.
- The breakdowns and the list of chats close by themselves after 15 seconds.
- A "NEW" button in the settings plays these features on the Touch Bar.

## 1.3 (23 December 2026)

- Tapping the context gauge shows what fills the context, and how much space is left until the chat gets compacted.
- Tapping the limit gauge shows how much of the 5-hour limit went to this chat, its agents and other chats. This is an estimate.
- An arrow takes you back to the pet. Tapping the text still opens the chat, tapping the gauges no longer does.

## 1.2 (23 December 2026)

- The app has a new name, Touch Pet. Before that it was called Touchbar-Tierchen. In the other languages it is called Helfer, Mascota and Compagnon.
- `scripts/install.sh` takes over the settings of the old version and then removes it.
- In German, running agents are now called "Agents", because "Helfer" is the pet.

## 1.1 (23 December 2026)

- The app now speaks English, Spanish and French as well as German. It starts in the language of your Mac, and you can change it in the settings.
- Commands that Claude describes in Spanish or French get the right reaction.
- The Ultracode guitar no longer starts when a background task happens to mention the word.
- When a step takes long, its time is no longer cut off at the end of the line.

## 1.0 (23 December 2026)

First public version.
