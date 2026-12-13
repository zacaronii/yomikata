# The regression check

`yomikata regress` reads every merged entry's bar screens again with the catalog's current scripts, the reader
runtime and `lib/`, and says what changed since the last night. It runs on the server that holds the games and the
harness's snaps, never in CI (which has neither), and it writes only names, numbers and hashes: never the game's
text.

## What it reads

A **bar screen** is a harness snap whose `.json` has rows read off its picture (`ocr`, written by `snap_lines`):
what a bar was measured on. Each night:

1. **Keep.** The bar screens of every game the catalog has a script for (the game named in the snap's `.json`,
   identified as `identify` does) are copied, whole, into scratch's `regress/keep/<id>/`, with their `.json`,
   regions and picture. One already kept is never written over. The harness never writes there (a snap's name
   is a plain name in `snaps/`), so a snap written later under the same name, or `snaps/` cleared, can't take a
   bar away: **the kept folder is what the check reads, and what must be kept** (about 1 GB for 27 games).
2. **Read again.** Each kept snap is read as `compare` with `reread` reads one, for longer: the script ticked 300
   frames over the still snap (`--frames`), its regions beside it, the cartridge from the game's file where the platform has one. Its
   agreement with the rows read off the picture, and the hash and length of what it said, are its reading. A bar
   snap kept with a **sequence** is read as in play instead (below).
3. **Judge.** Against `regress/baseline.json` (the first reading of each snap):
   - a screen has **fallen** when it is read worse than at its best so far: its agreement is down by more than 5
     points, or from 80% or more to less; the script says more beyond the rows than it did (a line twice, stray
     characters: at least 4 characters, and over a fifth of the rows'; not for a screen that read nothing and now
     reads its rows), which agreement doesn't show; the script no longer loads over it; or the baseline has it and
     it wasn't read at all (its script or its snap is gone). It stays out of the baseline and is reported every night
     until fixed or accepted;
   - the same text agreeing less with rows that were **read anew** is no fall: the script reads as it did. It is
     listed as changed, "the same text held to other rows", and its best starts over. Where the text has changed too,
     it is judged by the rows its baseline was taken against, kept in `regress/held.json` (game text: as private as
     the kept snaps), so that new rows and a worse reading on one night can't hide each other;
   - a reading that changed otherwise is **changed**, noted, and becomes the baseline. The best agreement so far is
     kept beside it (`best`), and the least text beyond the rows (`added`), so small drops can't add up unseen;
   - a snap kept for the first time is **new**.

A script that has come to say more on purpose (a speaker's name, a choice's answers) falls too where the rows don't
have it. The change that does it says so, in its entry, so that it is reviewed with the script:

```json
"regress": {"accepted": [{"why": "says who speaks, which the rows leave out", "screens": {"<snap>": [1.0, 1.0, 5]}}]}
```

Each screen has three numbers: its best agreement before, its agreement now, and how many characters it says beyond its
rows now, as the report's line for the fall gives them (it leaves the last out where it is 0). A fall from that best, to that agreement or better, with no more
text beyond the rows, is listed as **worse, as accepted** with its why, becomes the baseline, and doesn't fail the night.
Anything worse than its line is still a fall. `"sequence": true` beside it asks for what `"regress": "sequence"` does.

`--accept <id>` is the way by hand: it takes all of an entry's fallen readings as its baseline, once they have been looked
at, and drops its screens that aren't read any more.

A night with no screen to read at all (a wrong scratch folder, the pool not mounted) is not a clean one: it ends with
status 2, writes neither report nor baseline, and the job says that the check didn't run.

## What it doesn't say

Agreement with rows says a script is **right** only if the rows were read off the picture by someone who hadn't seen
the script's text. A snap's `.json` says where its rows come from (`ocr_source`: `blind`, from `snap_lines` with
`blind`; `typed`, given by whoever played; `copied`, taken from what the script said; none, from before this was
kept, is unknown). The report counts the screens agreeing with blind rows apart; the others are **unchanged only**:
the script reads them as it did, right or wrong.

## Blind rows beside the others

A picture may show more than the script says on that screen: older lines still in the window, marks the script leaves
out. Held to blind rows such a screen would fall, though it reads as it did; left with its old rows alone, what the
blind reader saw would be lost. So both are kept. The screen's `ocr` stays what a fall is judged by, and the blind
rows stand beside it in its `.json`, as

```json
"ocr_beside": {"rows": ["…"], "source": "blind", "set": "set-01", "cause": "older lines still in the window"}
```

`cause` is `older lines still in the window` (each was said before, word for word), `marks only` (the letters agree)
or `not known`. The report names these screens by game, count and cause, and never counts one as agreeing with blind
rows; it says so when a screen has come to agree with them.

On 2026-12-12 the rows of 2,439 kept screens, each read blind off its picture, were written this way: 2,247 became
their screens' rows, and 2,086 of those agree with the script; 192 stand beside the old rows (130 not known, 38 older
lines, 24 marks only). Before it no screen's rows had a source.

## Sequences: a script that says a page as it types

Some scripts say a page only once they have watched it type: its typing position moving, then standing (Kaeru
no Tame ni Kane wa Naru), each character drawn in turn (a Super Famicom game that draws its window a character
at a time), a pointer set while it types and cleared at its end (a Dreamcast game). Over a still snap nothing
moves, and they say nothing. Their entries say `"regress": "sequence"`, and each bar snap is taken with the
snaps across its page's typing, named `<bar>-seq-00`, `-01`, …. The harness takes them with the bar snaps:
`said: {"after": 2, "before": [12, 8, 4, 2]}` on `steps` or `replay` keeps memory those frames before each
saying and writes it as the saying's snap's sequence; or a `steps` wait with `every` and `snap: "<bar>-seq"`
takes one every frame or few (as many as come to 512 MB of memory in a call: frame by frame on a console with
little memory); `replay`'s `marks` place snaps at given frames of a recorded route. The check
keeps the group with its bar, and reads it as a run: one reader, the group's snaps one tick each, then the bar
snap held 300 ticks; what is judged is the last page it says. Still offline, with no core: only memory, a frame
at a time. A sequence entry's bar kept still is named in the report, to be taken again with its sequence.

How many snaps a page needs is the script's: every frame where it follows each character drawn, a couple (one
while it types, one after) where it follows a pointer. A snap kept as a difference from the group's first is
small: memory changes little across a page's typing.

## After another: a script that skips the page already up

A script may take the page that is up when it starts as said, as Strange Journey's must for a player who loads a
state: over a still snap it says nothing, however long it is held. Its entry names two of its own kept bar snaps,
`"regress": {"after_another": ["<snap>", "<other>"]}`, and each of its bar screens is read as a run of two: one tick
over the first named snap, then the screen's own snap held 300 ticks, so that its page comes as a new one (the first
named snap itself is read after the second). Only what is said over the screen's own snap is its reading. The script
isn't changed, and the snaps are named so that a reading can be repeated. A script that still doesn't notice the new
page has read nothing, and is listed with those; so is a screen that shows the same page as the snap ticked before it.

Only an entry that asks is read this way. Tried over every screen that was silent at 90 frames on 2026-12-12, it
made all 118 of Strange Journey's speak and agree, one screen of another game speak without agreeing, and no other.

## Screens with nothing to read

Some kept bar screens have no text for the script to say: the window had closed, or the page stands half typed and the
script rightly waits for the rest. An entry names them, each with why (never the text), once the picture and the
memory have both been looked at:

```json
"regress": {"nothing_to_read": {"<snap>": "no window is on the screen"}}
```

The report then counts them in one line instead of listing them as read nothing, and names one its script does say
something over. It is not for a page the script should read and doesn't, nor for a snap taken too late to show one:
those stay listed, and are in [regress-gaps.md](regress-gaps.md).

## What it reports

`regress/<date>.md` (and the same on stdout): per game, its screens, how many agree, how many read nothing, how
many changed or fell; then each fallen and changed snap by name with its agreement before and after; **every game
with bar screens its script says nothing over**, with how many of its screens and (where not all) which, since
those are not checked and not a pass; the screens read as sequences, and a sequence entry's screens still kept still; the screens read after another snap,
by name, and after which; bar
snaps that can't be read (kept as a difference from a snap that is gone); and games with bar snaps but no
merged script. The exit status is 1 when anything
fell, 2 when there was nothing to read, 0 otherwise; with `--summary <file>` a fall also writes one line of counts and snap names there.

## Limits

The screens it keeps but can't check, by game and cause, are in [regress-gaps.md](regress-gaps.md).

A script reads a still snap only as well as the snap lets it. Some read nothing at all over one, and the
report lists them: a Game Boy or LoROM Super Famicom script that checks its build through the core's map of the
cartridge (a snap keeps memory, and gives the cartridge only where docs/script-api.md places it), and snaps
taken before the regions their script reads were kept. Scripts that say a page as it types read nothing over
a still snap: their bars are kept with sequences (above). Over a screen that reads nothing a fall can't show,
but a change still does. The check holds the catalog to what it read before, not to what was said
live at the bar.

How long the script is ticked was measured over the 4,398 kept screens of 2026-12-12: 714 read nothing at 40
frames, 600 at 90, 426 at 150 and 393 at 300, and 600 frames gave no more. No screen read worse for the wait.
A whole run at 300 frames, by hand on the owner's server on 2026-12-12, took 10 minutes.

## The nightly job

`tools/scripts/regress-job.sh` is the Unraid User Scripts job: it brings a clone of the catalog at main up to
date (the one step with the network), runs `regress` in the tools image with `--network none`, and on a fall
sends one Unraid notification with the summary line. Any other end but a clean one sends "the check didn't run",
with the step that failed and its last error line: silence means a clean night. To install it:

```sh
mkdir -p /boot/config/plugins/user.scripts/scripts/yomikata-regress && \
curl -fsSL https://raw.githubusercontent.com/zacaronii/yomikata/main/tools/scripts/regress-job.sh \
  -o /boot/config/plugins/user.scripts/scripts/yomikata-regress/script && \
echo "Yomikata regression check" > /boot/config/plugins/user.scripts/scripts/yomikata-regress/description
```

then, in Settings → User Scripts, set its schedule to Custom `30 3 * * *` (or another hour). Its paths are at the
top of the script, overridable in the environment.

**Nights it didn't run.** The last nightly report is that of 28 November 2026. The nights from 29 November to 12 December
have none (the report of 12 December is from a run in the day), and that gap is not a run of clean nights. The job's log shows it failing every night from 7 to 12 December (earlier nights aren't in the log):
the clone belongs to 99:100, root's git refused it ("dubious ownership"), and the job ended with status 2, which
notified nobody. A night with neither a report nor a notification is one to look into.
