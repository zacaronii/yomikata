# Chunsoft's PSP story programs: Machi (SN3)

Notes kept from Machi: Unmei no Kousaten Tokubetsu-hen (PSP, games/psp/ULJM05111.lua). Everything here was found
offline, from the disc and two snaps of the first chapter's opening, before any reading was run.

## The disc

- PSP_GAME/USRDIR/SN3/DATA holds a pair of files for each chapter, `<route><n>.SNB` (the story's program) and
  `<route><n>.GSF` (its font), 57 pairs. The pictures and movies are .pmf and big .bin files; the voice is at3.bin.
- jis2ucs.bin / ucs2jis.bin and libfont.prx are for the system font, used for names and menus only.
- BOOT.BIN is a plain ELF (EBOOT.BIN its encrypted copy), loaded at 0x08804000.

## The program (.SNB)

- 0x120 bytes of a table of places (big-endian halfwords; the places to jump to), then commands and text to the
  end. The game loads it whole, unchanged, at 0x08ECF7C0 and keeps how far it has got (from the file's start) in
  the word at 0x08FF89DC. A voice's number is (place - 0x120) / 2, taken where a 0x0F stands.
- Text: a byte below 0xF0 is a glyph's number; 0xF0-0xF7 and the byte after make the glyph 0xF0 + (both - 0xF000).
  0x0F is a voice's start (draws nothing), 0xFE asks where to go on (a place lookup); 0x00, 0xFD and 0xFF start a
  command: its number is the byte after (0x03-0xD2, a table of 208 handlers at 0x58CA8 in BOOT.BIN, number - 3),
  then its arguments, read by two routines (a byte at 0x13AD0, a big-endian halfword at 0x13B34). 0x24 takes
  halfwords up to 0xFFFF. Numbers below 3 or above 0xD2 end the script's turn.
- The game keeps its own table of command lengths (0x164BC in BOOT.BIN, a jump table at 0x6C4A8): 0x07, 0x11
  and 0x43 a byte then halfwords up to 0xFFFF, 0x24 halfwords up to 0xFFFF, 0x0C three bytes, a name up to a zero
  byte and three more. It steps through the halfwords two at a time from the command's start, and for 0x11 that
  misses an 0xFFFF at an odd place: 0x11's handler reads six bytes, which the programs bear out.
- Jumps (0x24's halfwords, 0xFE) land on places of the table at the program's start, but the table also lists
  places in the middle of a stretch of text, so a reader that cuts a stretch at a place should only do so when the
  game didn't come straight from the wait before.
- Page commands: 0x1B waits for a press (and clears), as do 0x18 and 0x19 (the same handler); 0x20 waits and goes
  on on the same page; 0x14 is a new row; 0x13 clears the page. Glyph 0x4E and 0x4F draw nothing (a new row and a
  space).
- The argument counts were taken from the handlers (the reads each makes, through its calls), checked against the
  game's table of lengths, and by walking all 57 programs from 0x120: every one walks to its end, and of 1,285,904
  glyphs all but 904 (0.07%, in menus' and names' stretches drawn another way) have a picture in their chapter's
  font.

## The font (.GSF)

- A table of big-endian halfwords, a glyph's place / 4 (the table's first entry is its own size / 4), then the
  glyphs: width, height, and the picture as nibbles, a nibble a pixel (0 blank, 15 - value the ink), 0xF a run
  (the next nibble, as many times as the nibble after + 4). Read by 0xAEF0 in BOOT.BIN.
- The game loads the chapter's font whole and keeps where in the word at 0x08879860. The glyph for a number is
  0x000-0x0EF the one-byte codes, 0x0F0 on the two-byte ones.
- Glyphs 0 to about 0xE1 (punctuation, digits, Latin, kana) are the same in every chapter; after that each chapter
  numbers only the kanji and sizes it uses, so a number means another glyph in each. The 57 fonts hold 6,292
  different pictures (the text size and some larger ones). A glyph is known by a hash of its bytes (FNV-1a over
  width, height and the nibbles it takes), one for one with the pictures; games/psp/ULJM05111.tbl maps those.
- The table was read off the pictures by OCR (manga-ocr) of rendered lines from the programs, each glyph voted over
  the lines it is in, and single glyphs for the rest.

## With 428 in mind

428: Fuusa Sareta Shibuya de (PSP) is not this engine. Its BOOT.BIN is blank (the program is only in the
encrypted EBOOT.BIN), and its data is CRI CPK archives (a01.cpk and on) holding .gim pictures, .csb, .at3 and
.pmf: no .SNB or .GSF pairs. Machi's routines (the glyph decoder, the text router, the 0x10F0 offset) are not in
Kamaitachi no Yoru 2's PSP program either, though the two share about 30% of their code windows. What carries over
is the method: find the loaded program by matching a disc file's bytes in a snap, then the word that walks it
among the words pointing into it, then the code that reads it.

## 428's disc, read since

- USRDIR holds 46 CRI CPK archives (version 5, CPKMC2.08.11). The header's @UTF table is at 0x10 (plain here;
  CRI's masked tables start without "@UTF"), the TOC's at TocOffset + 0x10, and a file's FileOffset counts
  from the TOC. A file whose FileSize is below its ExtractSize is CRILAYLA: compressed from its end backwards
  (a bit for a byte or a copy; a copy is 13 bits back + 3 and a length in 2, 3, 5, 8, then 8-bit steps),
  with its first 0x100 bytes kept plain after the compressed part.
- The story is scriptdatafilechunk.cpk: to.flo, plain, the flowchart's scenes by name; to.sns, the scenario.
  to.sns starts "CSD-CSCN" and is XORed with its own first 16 bytes, repeated from the file's start (the key
  shows through every zero). Undone: at 0x100 a count (38), three words, then (size, offset) pairs, each a
  block of bytecode of about 100-130 KB.
- The text in the blocks is not plain Shift-JIS: some pairs read as kana, but most leads are 0x86 and 0x87
  with trail bytes out of range, so each character carries a further code, not yet known. The program that
  undoes it is only in the encrypted EBOOT.BIN; a snap of the game in memory holds it decrypted.
