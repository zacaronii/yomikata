# Known gaps in the regression check

Bar screens [the regression check](regress.md) keeps but can't check, as their scripts say nothing over them (or
can't load). None is a pass, and none says the script is wrong: each was read in play at its bar. Measured on
2026-12-12 over 4,398 kept screens, each held for 300 frames: 393 read nothing. 118 of them are NDS `BMTJ`'s, whose
script takes the page already up as said; they can be read after another kept snap. The other 275:

| Why | Screens | Games |
| --- | ---: | --- |
| The script says a page as it types, and the snap holds a page already typed | 224 | SCPS-10069 104, SCPS-10056 60, SCPS-10067 33, SCPS-10053 27 |
| Its sequence starts partway through a paused page, so the script rightly says nothing | 2 | SFC-819B137D |
| The script won't load: its check of the build fails | 1 | NUS-NAFJ |
| The snap was taken once the script's page had passed (below) | 24 | NUS-NAFJ |
| It loads and says nothing; the cause isn't known | 24 | SLPS-01160 7, CVIJ 4, TDVJ 4, AGCJ 2, C32J 2, ADMJ 1, SFC-9EA60A02 1, SLPS-01100 1, SLPS-02274 1, SLPS-25135 1 |

The first 226 need their sequences taken (again) in play: see "Sequences" in regress.md.

## NUS-NAFJ

Its script says a page while the word for where the bubble has got to stands just past the page's end. In the 24
snaps the picture still shows the page, whole, and memory has gone on:

- 14: the next page has begun, with none of it typed. Its count of typed bytes is 0, and the page in the picture
  ends just before it.
- 3: the bubble is past the page's end, or still typing: the last command before it isn't one the script stops at.
- 7: the two words the script follows hold something else (in 6 of them the number 1.0), so they tell nothing of
  the page, though its bytes are still in memory. Why the game writes there isn't known.

No change to how long or how a still snap is ticked brings such a page back. A snap taken a little earlier, or a
sequence across the page's end, should; neither has been tried.

The one that won't load fails the script's check at 0x80040000. Those 16 bytes are pointers, the same in the 80 other
snaps and different in this one, which comes from the same cartridge: they aren't fixed for the build, so the script
could refuse the right game in play too. The check wants bytes that never change.
