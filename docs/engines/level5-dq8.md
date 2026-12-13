# Level-5's PlayStation 2 windows: Dragon Quest VIII

Notes kept from Dragon Quest VIII's script (games/ps2/SLPM-65888.lua). Dark Chronicle is the same maker's and not
looked into.

## The disc

- DATA.DAT holds every file, DATA.HD6 says where each is. HD6 is a header of 13 words, a pool of name pieces (each
  ended by a zero), the files' names, and a table of 8 bytes a file: two bytes of where its name starts, three
  bytes of place (its low two bits are flags, the rest the sector in DATA.DAT), three bytes of size in 16-byte units.
- A name is a run of piece numbers ended by a zero: one byte below 0x80, or two, the low seven bits first.

## The text

- A story scene (`event/eNNN/…txt`) is Shift-JIS: `@number`, then the page. A town's people and the menus
  (`event/villager/message/*.bin`, `meswin/*.mes`) are codes: a count n, a size, n pairs of (number, offset), each
  message at the word offset + n - 1.
- A code is a place in a font's table (`meswin/fonttbl_l3.bin` large, `fonttbl_s3.bin` small: 8 bytes, the count of
  characters at +4, then each one's Shift-JIS). Both tables stay in memory, so a script needs none of its own.
- From 0xF000 on a code is something else: 0xFA00-0xFBFF names and numbers put in as the message is laid out (0xFAFA
  the hero), 0xFD00-0xFDFF drawn marks (0xFD22 ＊, 0xFD23 「), 0xFF00 a new row, 0xFF01 the end.

## The window

- One kind of object for every window, 0x2078 bytes: its glyphs from +0x1D4 (8 bytes each: code, x, y, colour),
  their count at +0x11D4, how many are drawn at +0x1D0, the page at +0x134, its kind at +0x188 (9 a message, 1 a list
  of answers), the small font at +0xAC, the message file at +0x2070. A message is laid out whole, names put in,
  before its first character is drawn, whichever of the two kinds of text it came from.
- A message added to one still up is put after it: the first's end (0xFF01) becomes 0xFF03, and the page goes on.
- An event's windows are emptied as they close; a shop's keep their last text, and only the list of menu windows
  that are up tells. The addresses are in the script.
- A fight's two windows are emptied at the end of a round, and the second (what came of it) when a line without one
  follows (seen in snaps). Not known: whether the first is emptied between two equal lines in a row (the same enemy,
  the same damage). Every damage line kept had the next blow's own line after it, so the case never came up.
