# Known gaps in the regression check

Bar screens [the regression check](regress.md) keeps but can't check, as their scripts say nothing over them. None
is a pass, and none says the script is wrong: each was read in play at its bar. Measured on 2026-12-12 over 4,398
kept screens, each held for 300 frames: 393 read nothing. 118 of them are NDS `BMTJ`'s, whose script takes the page
already up as said; they can be read after another kept snap. The other 275:

| Why | Screens | Games |
| --- | ---: | --- |
| The script says a page as it types, and the snap holds a page already typed | 224 | SCPS-10069 104, SCPS-10056 60, SCPS-10067 33, SCPS-10053 27 |
| Its sequence starts partway through a paused page, so the script rightly says nothing | 2 | SFC-819B137D |
| The snap was taken once the script's page had passed, or the words it follows hold something else (below) | 25 | NUS-NAFJ |
| It loads and says nothing; the cause isn't known | 24 | SLPS-01160 7, CVIJ 4, TDVJ 4, AGCJ 2, C32J 2, ADMJ 1, SFC-9EA60A02 1, SLPS-01100 1, SLPS-02274 1, SLPS-25135 1 |

The first 226 need their sequences taken (again) in play: see "Sequences" in regress.md.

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
