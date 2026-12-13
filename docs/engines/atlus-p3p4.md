# Atlus's PlayStation 2 messages: Persona 4 and Persona 3

Notes kept from Persona 4's script (games/ps2/SLPM-66978.lua, met its bar 39 of 41 over 3 scenes) and Persona
3's (games/ps2/SLPM-66445.lua, 40 of 41 over 3 scenes, on the same reader). Persona 3 shares about 40% of Persona 4's program code (masked windows of the boot
programs: a family, as Remember11 and Ever17 at the same figure). Shin Megami Tensei III: Nocturne and the
Digital Devil Saga games are another engine (about 1% shared with these two) whose messages are laid out the
same way: games/ps2/SLPM-65242.lua on the branch nocturne.

## The disc

- DATA.CVM is a CRI CVM: a header, then a plain ISO 9660 image from its fourth sector (read it with the
  sector numbers offset by 3).
- An event's messages are an MSG1 section inside its `EVENT/Exxx/*.PM1` file; EVENT_DATA/SCRIPT's .BF scripts
  hold only small parts. Persona 4's opening: E050 has no text, E090 is the Velvet Room.

## The text

- Two bytes a character: glyph = (first - 0x80) * 128 + (second - 0x80) in FONT/FONT0.FNT. 0x0A starts a new
  row; a byte 0xF0-0xFF is a function with (low four bits) * 2 - 1 bytes after it (left out of what is said).
- FONT0.FNT is Atlus's font: a header, then glyphs Huffman-packed (a tree of nodes, a position for each glyph,
  the bits read 16 at a time from the low one), square, four bits a pixel (Persona 4: 32 by 32, 3,593 glyphs;
  Nocturne: 24 by 24).
- Persona 4's table (games/ps2/SLPM-66978.tbl) was built, not read glyph by glyph: glyphs 0-339 are laid out as
  Nocturne's font0 (ASCII, kana, the first row of symbols), so Nocturne's readings carry over; 454-3418 are the
  first level of JIS X 0208's kanji in order (computed); the tail (level-2 kanji, numerals, icons) was read off
  the pictures. Check such a guess by decoding a whole event script with it: a wrong start shows as kanji two
  or more places off (it did once, at 452 instead of 454, from a sheet's column count misread).

## Messages (MSG1, as loaded)

- Section: `MSG1` at +8; the count of messages at +0x18; from +0x20 a pair for each, its kind (0 a dialogue,
  1 a choice) and its record's address (absolute once loaded); after them the speakers' names table (its
  address and count), each name in the same code.
- Dialogue record: a name (24 bytes), the count of pages (a halfword), the speaker's number (a halfword,
  0xFFFF none), then the pages' addresses.
- Choice record: a name, a halfword, the count of answers (a halfword at +26), a word, then the answers'
  addresses from +32. A choice follows its dialogue in the section's table.

## The window's choice (Nocturne and Digital Devil Saga)

The window's words are Persona 3's but for the choice: while one waits, the low byte of +0 is 0x24 (0x20 beside the 4
of a page), the page equals the count, the cursor is at +0x54 and the count of answers at +0x56 (halfwords), and +0x34
is 0x100, never 0x1FF as in Persona 3. The window is taller by then, so its top (+0x18) isn't the plain one's. A film's
choice in Digital Devil Saga 2 has no message: its answers are read off the rows it draws (lib/dds3msg.lua).

## The window (Persona 4)

- A fixed object at `0x00F9E2A0`: +4 the section; +0x1C the message shown; +0x2C the page shown and +0x2E the
  count of pages (halfwords); +0x24 0x101 while a page is up, 0x1FF while a choice waits (the page number then
  equal to the count).
- +0x34 is 2 only once the window is up with its page. After a cut in a scene the page's number is set well
  before the window shows: read a page only while +0x34 is 2, or it is said on a screen that shows nothing.
  The low byte of +0 goes from 2 or 3 to 4 at the same time.
- A page types in over a few dozen frames; the script says it once it has stood 20 frames with the window up.
- Not this window: the help pop-ups (another window), the menus.
- Found from snaps a press apart in the first message of the game (the difficulty's question): the one object
  that pointed at both the section and the message shown, whose halfword turned 0, 1, 2 with the pages.

## Playing it in the harness

- PCSX2 loads once a harness: plan a new session (and a saved state) wherever you'd load again.
- The title and menus ignore a press while they are still appearing: wait until the picture stands.
- The name screen wants at least two characters a field: circle enters a kana, square converts, circle keeps
  the first candidate, R1 goes to the given name, start ends (refused until both are filled), then yes.
- Pacing that met the bar (kept as the game's recipe): a press, a wait of 320 frames (a long page is still
  typing at 200, and a press there only finishes it), stop after 3 quiet presses or at a choice; `said` after
  40. A choice: look, then the first answer.
- `replay` presses at the frames recorded with whatever script ran then. After a change to when the script
  says a page, a snap long after the saying can come after the next press and show nothing: play the bar
  live with the final script, or snap soon after each saying.
- A saying goes to the first snap after it, which may be a step's snap taken a moment before the `said` snap:
  compare one snap per saying, the one that carries it.

## Persona 3 (what differs)

- **The text and the table**: in memory the story's pages are in Persona 4's code, over a FONT0.FNT laid out as
  Persona 4's (the same characters at 0-3418, picture against picture; the tail matched by picture). The
  disc's event files (EVENT/Exxx/*.PM1) decode instead with Nocturne's order, which the game doesn't show:
  check a table against memory in play, not against the disc alone. The dialogue's own font
  (FONT/ADVFONTALL.FNT: 5,171 raw 24 by 26 glyphs, four bits a pixel, in Shift-JIS order after a 0x54-byte
  header) is what the window draws with; a script doesn't need it.
- **The window is made where memory is free**, not at a fixed address: it moved between the setup's messages
  and the story's first scene. The game keeps it in its list of objects: nodes 0x34 bytes apart from
  `0x0084C810` (the one before, the one after, the node's number, then four places for an object). Walk the
  nodes and take the first object shaped as a window.
- **Its fields are Persona 4's, 0x10 further on**: +4 the section, +0x2C the message shown, +0x34 0x101 while
  a page is up and 0x1FF while a choice waits, +0x3C the page and +0x3E the count of pages; the low byte of +0
  is 4 while the window shows its page (2 or 3 while it comes in).
- **A choice is drawn over the message's last page, dimmed, with its speaker**: the script says the answers
  with that page and gives the page's speaker, so a choice's screen agrees with what was said. Five of 41
  screens of the bar were choices; the one that didn't agree was the shortest of them.
- **The way there**: the same memory card, title and menu as Persona 4 (wait for a menu to stand before
  pressing); the opening film runs into the contract's name screen (the same two-kana rule); the story starts
  in the dormitory at night. Answering each choice with its first answer through `steps`'s `on` kept the bar's
  run to three calls.
