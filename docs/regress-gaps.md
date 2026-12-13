# Known gaps in the regression check

Bar screens [the regression check](regress.md) keeps but can't check, as their scripts say nothing over them. None
is a pass, and none says the script is wrong: each was read in play at its bar. Measured on 2026-12-12 over 4,398
kept screens, each held for 300 frames: 393 read nothing. 118 of them are NDS `BMTJ`'s, whose script takes the page
already up as said; they can be read after another kept snap. The other 275, less the 74 read since by sequence
(below):

| Why | Screens | Games |
| --- | ---: | --- |
| The script says a line as it types, and nothing in memory points at the line once it is typed | 150 | SCPS-10069 84, SCPS-10056 60, SCPS-10067 6 |
| As much is needed from before the snap, for another reason: its sequence stops too early; the talk had to be seen coming up; the line is gathered piece by piece (likely: not proven) | 4 | SFC-819B137D 2, SLPS-02274 1, SLPS-25135 1 |
| The snap was taken too late: the picture still shows the page, and memory has gone on (its window closing, or the next page begun) | 36 | NUS-NAFJ 25, CVIJ 4, TDVJ 4, AGCJ 2, SLPS-01100 1 |
| A page inside a message, waiting for a button, which the script didn't know: now read | 7 | SLPS-01160 |
| The script's pointer is 0 though a line is on the screen; why isn't known | 2 | C32J |
| Nothing to read on them, as their entries say | 2 | ADMJ 1, SFC-9EA60A02 1 |

The first 190 need their snaps or sequences taken again in play: see "Sequences" in regress.md.

In CVIJ and TDVJ the window's state on those screens (11 and 12) looks like a choice waiting, with its answers still
there. It isn't: the pictures show the window fading after the press, and ordinary pages pass through it as well.

## Yarudora series (SCPS-10053, SCPS-10056, SCPS-10067, SCPS-10069)

Their lines were looked for in memory, and every word there for an address, an offset or a count that follows the
line from screen to screen: there is none. So the memory of each line's typing was taken, by playing a recorded
route again (2026-12-12: 4 calls a game), and put in front of the snap already kept, whose picture and rows stay as
they were: 60 frames back from the saying, every third, and the snap 2 frames after it. Every screen taken so reads
and agrees. Many screens are kept more than once; counted once each, by their rows:

| Game | Different screens silent | Now read by sequence | Left |
| --- | ---: | ---: | ---: |
| SCPS-10053 | 27 | 27 | 0 |
| SCPS-10056 | 30 | 0 | 30 |
| SCPS-10067 | 33 | 27 | 6 |
| SCPS-10069 | 32 | 20 | 12 |

The 48 left lie on no saved route: they have to be played again. SCPS-10069's 20 have their sequence on one of their
copies (`yd7-…`); the other copies stay unread, as they would check nothing more. The report names every screen of
these games kept still as wanting its sequence, choices among them, though some of those speak.

## NUS-NAFJ

Its script says a page while the word for where the bubble has got to stands just past the page's end. In the 25
snaps the picture still shows the page, whole, and memory has gone on:

- 14: the next page has begun, with none of it typed. Its count of typed bytes is 0, and the page in the picture
  ends just before it.
- 3: the bubble is past the page's end, or still typing: the last command before it isn't one the script stops at.
- 8: the two words the script follows hold something else (in 6 of them the number 1.0), so they tell nothing of
  the page, though its bytes are still in memory.

The script is fragile there: the two words look like part of a program's stack, which the game uses again for other
things. A sounder script would follow the bubble's own structure, which hasn't been looked for.

No change to how long or how a still snap is ticked brings such a page back. A snap taken a little earlier, or a
sequence across the page's end, should; neither has been tried.

## Build checks

A script that refuses the right game reads nothing of it, so each check was run over the snaps of its game, the kept
ones or else loose ones of the harness (2026-12-12). Two refused some of their own, as they compared memory that changes in play: NUS-NAFJ (1 of 81)
and SFC-A07624CD (4 of 33). Both now compare the game's code or the cartridge's header.

**Build check not tested**, as no snap of the game is kept: AGB-A3GJ, AGB-ASBJ, SCPS-10088, SLPS-00097, SLPS-00102,
SLPS-00215, SLPS-00405, SLPS-02000, SLPS-02100, SLPS-02785.
