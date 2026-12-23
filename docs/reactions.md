# When each reaction should appear

What counts is what Claude is doing from your point of view, no matter which tool it uses. The names are the ones in `Sources/Reaction.swift`.

## Claude is working

| Reaction | Appears when | Must not appear when |
|---|---|---|
| `denkt` (thinking) | Claude thinks, up to 25 s (12 s with effort xhigh or max) | a tool has been running for more than 1.3 s |
| `gruebelt` (pondering) | it thinks for 12 to 25 s with effort xhigh or max | right after a short tool |
| `tueftelt` (puzzling) | it thinks or writes for more than 25 s | a tool is running |
| `plant` (planning) | plan mode, or a new task list | an item on the list is ticked off |
| `liest` (reading) | looking at text or code, checking a status | looking at pictures |
| `betrachtet` (looking) | looking at a picture | text files |
| `sucht` (searching) | searching files or folders | the search is only part of a change |
| `schreibt` (writing) | creating a new file, by whatever means | output to /dev/null or a log |
| `tippt` (typing) | Claude is writing its next step | it is writing the answer to you |
| `aendert` (editing) | changing an existing file, also with sed or Python | only reading |
| `befehl` (command) | a command runs and nothing more specific is known | the main purpose is clear |
| `testet` (testing) | tests are running, even for a long time | test files are only read or written |
| `baut` (building) | something is compiled or packaged | a build script is only read |
| `installiert` (installing) | packages are being installed | |
| `sichert` (saving) | git add, commit, stash, tag, merge | git status, log, diff |
| `laedtHoch` (uploading) | something goes out: push, deploy, publish | something published is only read |
| `laedtRunter` (downloading) | getting a file from the web, git pull | sending a request to a server on the same Mac |
| `raeumtAuf` (cleaning up) | deleting is the main purpose | rm prepares something else |
| `startet` (starting) | starting a program or server | |
| `surft` (surfing) | reading a web page | |
| `recherchiert` (researching) | web search | searching in files |
| `delegiert` (delegating) | agents are working, even after Claude has answered | the last agent is done |
| `browst` (clicking) | using a browser | |
| `steuert` (remote control) | clicking and typing on the Mac | only looking at the screen |
| `iphone` | simulator or Android device | |
| `post`, `musik`, `termine` (mail, music, calendar) | messages, music and speech, calendar | the word is only part of a name |
| `malt` (painting) | a picture, video, diagram or design is made | a picture is only looked at |
| `daten` (data) | querying or analysing data | |
| `werkzeug` (tool) | another tool runs and nothing more specific is known | |
| `lernt` (learning) | a skill is loaded | |
| `geduldig` (patient) | waiting is the main purpose | sleep is a small step in between |
| `verdichtet` (compacting) | the chat is being compacted | |
| `dauert`, `schwitzt` (taking a while, sweating) | an unknown step takes over 2 or over 5 minutes | the step is known, such as tests, a build or a download |
| `rockt` (rocking) | Ultracode is switched on. The app goes by the word "ultracode" in your message, so asking about it is enough | the word only comes up in files, in Claude's answer or in a report from a background task |
| `antwortet` (answering) | there is text for you | a tool is running (it may cover the first 0.8 s of one) |
| `hakt` (ticking off) | the task list is updated and nothing else is running | real work is going on at the same time |
| `zeigt` (showing) | a file, picture or window is opened for you | publishing on the web |
| `fotografiert` (taking a photo) | screenshot, zoom | only looking at a picture |
| `kopiert` (copying) | copying or moving files is the main purpose | Claude calls it a backup (`sichert`) |
| `prueft` (checking) | comparing, checking that something is right | tests are running |
| `trainiert` (working out) | fitness services | |
| `forscht` (studying) | studies, papers | ordinary web search |
| `merkt` (remembering) | a note goes into Claude's memory | other notes |

## Claude needs you

| Reaction | Appears when | Must not appear when |
|---|---|---|
| `fragt` (asking) | a question is open | after your answer |
| `darfIch` (may I?) | Claude is waiting for permission | you have decided |
| `planDa` (plan ready) | a plan is waiting for approval | |
| `ungeduldig`, `huhu` (impatient, waving) | after 60 s, after 5 min | |

## Results

| Reaction | Appears when | Must not appear when |
|---|---|---|
| `losGehts` (off we go) | right after your message | |
| `fertigKurz`, `fertig`, `geschafft` (done) | the answer is there and nothing is running | a command or agent is still working, except servers |
| `hoppla` (oops) | a step failed | a search found nothing |
| `klingelt` (ding) | something in the background is done and Claude goes on | your own message |
| `abgelehnt` (refused) | you or the rules say no | |
| `gestoppt` (stopped) | you interrupt | |
| `fehler`, `limit`, `offline`, `anmelden` (error, limit, offline, login) | Claude can't go on for that reason | a single command failed |

## Time off

| Reaction | Appears when | Must not appear when |
|---|---|---|
| `hallo`, `tschuess` (hello, bye) | a chat starts, a chat ends | |
| `bereit`, `spaziert`, `kaffee`, `jongliert`, `angelt`, `tanzt` (ready, walking, coffee, juggling, fishing, dancing) | nothing to do | anything is running |
| `gaehnt`, `schlaeft` (yawning, sleeping) | nothing to do for 5 minutes, at night after 1 | anything is running |
| `gekitzelt` (tickled) | you tap the animal | |
