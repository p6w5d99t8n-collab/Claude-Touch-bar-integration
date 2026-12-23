# How often is the reaction right?

Measured on 22 December 2026. What counts as right was written down beforehand. The list in [reactions.md](reactions.md) is the current version, with the reactions and times that changed along the way.

| Test | Steps | Correct before the fixes | Correct after the fixes | Too vague | Wrong |
|---|---|---|---|---|---|
| Blind comparison, half that was held back | 150 | 103 | 134 | 6 | 10 |
| Blind comparison, all steps | 300 | 217 | 282 | 9 | 9 |
| Live on the Touch Bar | 22 (23 before) | 11 | 21 | – | 1 |
| Simulated events | 97 | 69 | 94 | – | 3 |

For the blind comparison, 300 real steps were rated without the rater seeing what the app had made of them. The rating was automatic. It was done three times independently, and the majority decided. The sample contains more rare reactions than normal use would, on purpose.

Only the first half of the steps was used to find and fix mistakes, so 134 out of 150 is the more reliable result. The second half was measured once after the fixes, and a few small changes came later. The 282 also includes the half that was used for fixing.

The live test had 23 steps before the fixes and 22 of them were repeated afterwards. The one mistake left was a background command that never showed up. It has since been fixed and checked again.

In the simulated test, 14 expectations had to be corrected along the way: nine because of new reactions, one because of the speech bubble, two because they were wrong and two because they lacked details that Claude Code really sends. The three mistakes left are all ffmpeg, which showed up as painting.

The mistakes that were fixed are now covered by tests, see `bigTest` in `Tests/Tests.swift`.

## Which reactions have been seen for real

| | Reactions | Which |
|---|---|---|
| Seen live in the right place | 51 | all others |
| Seen live, but only in the wrong place | 1 | `plant` |
| Only simulated | 15 | `tueftelt`, `steuert`, `darfIch`, `planDa`, `huhu`, `fertigKurz`, `fertig`, `geschafft`, `abgelehnt`, `fehler`, `limit`, `offline`, `anmelden`, `gaehnt`, `schlaeft` |
| Not checked one by one | 7 | `rockt`, `kaffee`, `hallo`, `tschuess`, `jongliert`, `angelt`, `tanzt` |

`fehler`, `limit`, `offline` and `anmelden` are hard to trigger on purpose.

## Known limitations

- Claude Code sends nothing while Claude is writing a long answer. The speech bubble only appears once the text is there.
- Servers and other things that never finish don't count as still running. Otherwise the animal would never be done.
- "Still building in the background" after an answer has only been simulated.
- Some connected services (MCP servers) report an ID instead of a name, so the app has to go by the name of the tool. Small calls, such as reading the units from a fitness service, then look like reading a file.
- When many short steps follow each other, each one may be visible for only 0.05 seconds. I'm leaving it that way.
- Claude Code stops commands after 10 minutes at most, so `schwitzt` (sweating) starts after 5.
