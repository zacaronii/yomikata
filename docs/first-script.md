# A first script, from a game file

How to get from a game you own to a script that reads it, with the harness (docs/harness.md) and nothing else:
no snapshots sent by a reader, no modified emulator. The steps name the harness's tools; an agent calls them,
and a person can through any MCP client. What the script may do is in docs/script-api.md.

Game text and pictures stay in the harness's scratch folder and in your own eyes. The repository gets
addresses, counts and the script.

## 1. Which game it is

`identify` gives the game's platform, its id and what names its build (a disc's boot-executable SHA-1, a
cartridge's header checksum). `load` it in the console's core.

```sh
yomikata new-script ps1 SLPS-01234 --title "題名 (Title)" --build <the hash>
```

writes `games/ps1/SLPS-01234.lua` and, where the game has no entry, a small `SLPS-01234.json`, and prints a test
to start from. Everything in the skeleton that is an address is a place to fill in.

## 2. To a line of text, and a way back to it

`steps` plays: buttons held, then a wait, with `shot: true` to see where you are on one sheet. Titles want a
long press of start more often than a short one, and intros run for thousands of frames: wait rather than press.

A name entry (a grid of kana with a bar of choices above it, such as the character set and an end choice) often
takes neither B nor start as "done": B goes back a character and start does nothing, while a press of the
confirm button types one more. Leave the grid by pressing up from its top row, which puts the cursor on the bar,
then move right to the end choice and press the confirm button. Take a picture after each press until you know
the screen: a few blind presses there cost a call each and change the name.

At the first line of story, `state_save` with `waypoint`. A waypoint keeps every move since power-on, so it survives a new
build of the core; `state_save` freely on top of it for the short way back.

## 3. Where the text is

With a line on screen, in this order (docs/harness.md, "Finding where the text is"):

- `find` with no needle: a game in a standard encoding shows its text here, often twice: the script where it lies, and the
  buffer it is typed into. The one to read is the one that changes with the screen.
- `find` with the line, or with parts of it.
- `changed` over snaps of a few pages when the script lies packed (no search finds a line, the cartridge or disc
  holds no readable text): the stretch that changes with each page is the buffer it is unpacked into, if any.
- `find_relative` when neither finds it: the codes are the game's own. If the game has a naming screen, use it
  first: entering a name a character at a time shows each character's code (docs/harness.md). Then the script needs a table beside it
  (`games/<platform>/<id>.tbl`), which grows from the codes each found line gives.

Take two snaps at different lines and ask `changed`: what differs is the text and whatever counts it. Look for
what says a line is *on screen* and *complete* (a flag, a count of characters typed, a wait state): `changed`
between a snap with the window up and one without, `same_as_a` and `same_as_b` with more snaps to narrow it.
`refs` finds what points at the text, when the text moves.

## 4. The build check

Snap early after power-on, at the title and in play, and ask `suggest_build_words` with the three. It gives
places that hold the same in all of them and the Lua lines that check them. Words taken from play alone are
often part of something loaded later, and the script then refuses the game at its title.

## 5. Write it, try it

Fill in the skeleton. `script_try` loads it on the running game (send what `yomikata bundle` prints, so `lib/`
modules are inside it); `steps` with `until` {`event`: "text"} runs to the next thing it says. Read what it says
against the screen. Decide what one emitted text is: a line, a page, what a window gained. A text that types
out is said when it is whole, not letter by letter. A choice's answers go out with `channel = "choice"` and the
cursor with `reader.cursor`.

`lib/` has what earlier games needed: `tbl` (a table and its decoding), `inplace` (a script read where it
lies), `tiles` (a window kept as tiles, and what a scrolling window gained), `markup`, `glyphs` (pictures of
characters by a dictionary), `gbtiles` (a Game Boy tile map's cell as a picture, for a menu or box drawn from tiles
of its own: Dragon Quest III's yes/no box).

## 6. Check it

A script is called checked when it has read **the story text of the game's first hour, compared with about
thirty screens over three scenes or more**. Fewer is a first version, and says so (`status` partial, and the
counts in its sources). The reason for the scenes: an address found in one scene may be on a stack, or belong
to that scene only, and a script can read one room perfectly and nothing after it. That has happened.

Play with the script loaded, and let it say when to take a picture:

```json
{"steps": [{"buttons": ["a"], "hold": 3, "wait": 120, "times": 60}],
 "on": {"text": [{"wait": 40, "snap": true, "shot": true}]}, "prefix": "room1"}
```

Each time the script says something, the game runs on a little and a snap and a picture are taken: the
pictures come back as a sheet. `on` comes after the step the text came in, so a page that gives way to the next
within a step (a shout, a line that closes by itself) is gone by then: `"said": {"after": 2, "shot": true}`
beside the steps snaps the moment the script says it instead, mid-wait, as `<prefix>-said-00` on. The rows of each come from someone who hasn't seen the script's text: `sheet` with `blind`, then `snap_lines` with `blind` (docs/harness.md, "A bar's rows are read blind"). Take
snaps where there is no text too (the title, a menu, a walk): a script must read nothing there. Do this in
each scene: another room, a battle, a film, after a save is loaded. Then

```json
{"scenes": {"the first room": ["room1-000-on01", "…"], "the town": ["…"], "a battle": ["…"]}, "live": true}
```

to `compare` (with the script) counts the agreement and says whether the bar is met: thirty screens with text
from play (those that show none are counted beside them, not among the thirty), three scenes or more, nine in
ten of those with text read as shown, nothing read where there is none, no snap taken after a memory write, and every screen's rows read blind. Where the game has an entry with a layout, give `compare` the entry as well.

A game with furigana has them measured too: give `snap_lines` each screen's furigana as they stand on its
picture, `"ruby": {"<snap>": [["<base>", "<reading>"], …]}` beside `screens` (each reading with exactly the
characters it stands over, as docs/script-api.md asks of a script). `compare` scores each screen's pairs against
the script's (those both have, over the larger count: a reading missed and one too many both count), and the
bar wants nine in ten of the screens with furigana read to agree, beside the text's.

After a fix to the script or its table, `"reread": true` beside `"live": true` checks the fix on the snaps
already taken before you spend calls on a fresh run: it runs the script as it now is over each snap's memory, as
without `live`, instead of counting what was said on the way to it. Every snap is re-read the same way, those
taken with no script loaded too (without `reread` those are refused); the answer gives the agreement by scene and
the counts, and says how many were re-read. It never meets the bar: a script can read a still snap right and
still fail in play (when a page is said, or said twice), and the bar counts play, so run the stretch again with
the fixed script for it. A re-read reads a still snap, so a script that says a line only as it appears reads
nothing there, and `scrolls` doesn't go with it.

Also: `repeat` a few steps to see that the core repeats itself here; load a state and see that the script says
the line that is up, once; and `script_try` it on the earliest snap's moment (`state_load` with `waypoint` and `replay`, or a
fresh `load`) to see the build check hold from the start.

How many calls it took is in scratch: the harness writes a line for every tool call to `record/calls.jsonl`
(when, which run of the harness, the game, the tool, its arguments in short), and `yomikata calls <scratch>`
sums them by game: calls, runs, failures, and calls by tool. Put those numbers in the pull request.

## 7. The test, and the pull request

Paste the test `new-script` printed into `tools/tests/test_scripts.py` and make its memory look as the game's
does: the script must say the line, say nothing when the window is down, and refuse another build. Then:

```sh
yomikata validate && yomikata index && pytest tools/tests
```

In the pull request: the game and build, the core and its SHA-256, the counts from `compare`, what was played
(how far into the game, which kinds of text), and what wasn't reached. If memory was written to reach a moment
(a waypoint's way with a write), list every check that relied on it and what was written. No game text beyond a sample line or two in
the description, and none in the repository.
