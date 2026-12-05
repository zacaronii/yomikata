# Games begun and parked

What was found in a game that was begun and not taken to its bar, so that it can be picked up again without
finding it twice. Addresses and codes only: no lines of the games' text, no names. A state's name is one kept in
the harness's scratch (`states/`), where it may or may not still be.

## Final Fantasy VI (Super Famicom, SFC-0ACC8D36)

Parked at 111 of its 300 calls, resumed and parked again at 153 and at 180, and again at 220 (a stretch of 60,
for the event finder's first real test, stopped at 240; 20 left unspent): the reader now says the opening's
pages, but the next talk is past the mines' fights, further than the calls went.

- **Core**: bsnes_mercury_balanced. HiROM: a script reads the cartridge at `0xC00000` + its file offset.
- **The text** is never in work RAM. A 24-bit pointer at `0x7E00C9` (low), `0x7E00CA`, `0x7E00CB` (bank) walks the
  script in the cartridge as a page types (found with `advancing` over one page's typing; the opening's talk is
  at bank `0xCD`).
- **A page's codes**: `0x12` a new page (most often followed by `0x00`); `0x16` and a byte a timed wait; `0x11` a
  wait for the button; `0x01` a new row; `0xFF` a space; `0x14` and a byte a command. `0x1C`-`0x1F` and a byte are
  kanji. A single byte is a kana, a sign, or a dictionary entry of two characters or more (`0xE5`, `0xEB`, `0xDB`
  and `0xE8` are such entries). Read forward from a page's start, so that a kanji's second byte isn't taken for a
  command.
- **Codes read in play** (one page aligned with its picture): ま 9D, れ AD, な 93, が 2B, ら A7, に 95, た 7F, し 77,
  と 87, か 6B, い 8D, つ 83, を BB, ア 8A, マ 9C, で 45, ー C5, … C7, 「 D0, digits `0x53` + the digit. Kana that
  stand together in the fifty sounds don't stand together in code, so `find_relative` doesn't fit them.
- **The font** isn't in the cartridge in any form `rom-font` knows (1 bit, rows of 12 or 16, the Super Famicom's
  2- and 4-bit tiles): most likely packed. Video memory holds each page drawn as tiles, and a small menu font,
  neither in code order. So the table has to come from play, with the dictionary's entries from its table in the
  cartridge once their codes are known.
- **Fights**: `0x7E0002` is `0xFF` out of a fight and `0x00` in one (`advance_through` with `differs` `0xFF`). The
  fight's command cursor wraps; with it on the item command, `a` opens an empty list (a `first` of `up` sets it).
- **States**: `ff-a` the title; `ff-c` after the opening's talk; `ff-f` in town before a fight; `ff-l` in town
  after it; `ff-m` walked north into the town's edge.
- **Next**: find the party's place on the map (compare snaps a step apart), then `walk_to` between the story's
  beats, `advance_through` through the fights, and the table from the pages on the way.
- **Resumed (calls 112-153).** A reader works: each frame it reads the pointer, and once it has stood 20 frames just
  past a wait (`16 xx`, or `11` and a byte) it reads the page back to its `12`, then forward, kanji as two bytes,
  `14`/`16` and their byte skipped, rows at `01` (branch `final-fantasy-6`, script and table, not for merging).
  The first page of a message has no `12` before it: the start has to be where the pointer jumped to, or the read
  runs back into the bank before. Offline on the cartridge and live from the title it said the opening's pages.
- **The table so far**: 112 codes, from six pages of the opening held against their pictures (the pictures are
  sharp; the intro's 2nd and 4th pages were taken mid-fade and are dark). Digits are full width on screen
  (`0x53` + n is `０` + n). Dictionary words met: `DB` った, `DC` 幻獣, `DE` して, `DF` 世界, `E3` から, `E5` 魔導,
  `E8` 兵士, `EB` の力, `EC` じゃ.
- **The party's place**: the tile numbers, a byte each, x at `0x7E00AF` and y at `0x7E00B0` (found from one call of
  pushes with a snap after each, read outside the harness; `cursor_find` gave other words). `explore` on them, with
  `fight` on `0x7E0002`, maps a street in one call.
- **The town, from ff-l**: the street is 31 places, x 33-38, rows 1-17. Up at (37, 1) the map changes (state ff-q):
  a way of 13 places, x 25-26, rows 43-52, that ends under a house; up there doesn't move the party. The side way
  west at rows 10-12 ends at x 34 on a bridge, a steam pipe beside it (ff-t); left doesn't move. With `diagonals`
  the maps are the same. What isn't known: whether a guard or an event must come first, or a door that `explore`
  can't see (a change of map takes longer than a push) leads on. **Next**: `map_picture` on both maps and a long
  push at each edge, by eye, before more exploring.
- **States**: ff-p1 after the opening's talk (from the title, 60 presses), ff-q the second map, ff-t on the bridge.
- **The room** (calls 154-180): u16 at `0x7E1F64` names the map (19 the street, 39 the second map; copies at
  `0x7E0B46` and `0x7E0B98`), found from snaps on both maps. `explore` with `room` 0x7E1F64, `room_size` 2 sees
  a map change as a door, but only with a push long enough for the change to be over: at `step` 16 the second
  map showed no door at all, not even the way back down; at `step` 40 it showed that door, and the longer pushes
  went past the old dead end under the house, up to row 37 and across to x 30.
- **The way on**: from the second map's top, (30, 37), a guard's window opens and a fight follows (Magitek armour
  against guards and dogs; `a` alone won it, and `fight` with `holds` 30 counted no fade as a fight). After it the
  way north is open to (31, 22), where a page of the soldiers' talk comes up and the walk goes on north.
- **Not yet known**: why the reader said neither the guard's page nor the soldiers' page live (both were on the
  pictures; the guard's was already open when `ff-u1` was saved, and the first press closed it). Check the
  soldiers' page offline on a snap before the next run.
- **States** (this stretch): `ff-u1` at (30, 37) with the guard's window open, `ff-u2` after the guards' fight,
  `ff-u3` past the soldiers' page at the north end.
- **The people** (calls 181-220): `things_find` from the party's place in pixels (words at `0x7E086A` across and
  `0x7E086D` down, three bytes apart: an object record) finds the object list by itself, 41 bytes a record, the
  party's first. At `ff-u3` the four things near the party pressed `a` to no effect against not pressing (the
  party's own escort): the story moves by walking here. The door on, north at (31, 21), leads to the mines,
  where random fights come every few steps (`explore`'s fight watch presses through them, and the map grows
  slowly).
- **The reader fixed** (branch `final-fantasy-6`): a message's last page ends on its 0x00, where the pointer
  stands, and was never said; a message's first page has no 0x12 before it, and the search back ran into what
  lies before the message (bank 0xCD opens with a table of every byte). The reader now notes where the pointer
  jumps to when a message begins (one byte past its start, its 「) and reads no further back. Live from the
  title it says the opening's nine pages (four of narration, said as they fade in: snaps 30 frames after the
  saying are readable, brightened), the soldiers' talk among them. The table has 29 more codes (8 from the
  town's soldiers' page, 21 from the opening). A narration page opens with code 07, not in the table.
- **Where the bar stands**: the opening (4 pages), the soldiers on the cliff (5), the town (the guard's page and
  the soldiers' page): 11 screens over 3 scenes, where 30 are needed. The rest is past the mines.
- **Tool that would get past it**: `explore` maps one room; the mines are several, with fights on the way. A walk
  that goes through each door it finds into the next room, maps that one, and keeps going (the rooms as a graph,
  by the room value), stopping as soon as the loaded script says something, would reach the next talk in a few
  calls instead of one call a room by hand.
- **States**: `ff-p2` after the opening's run of presses, `ff-u4` past the north door (the mines' edge), `ff-u5`
  after a fight there.
- **The mines** (calls 241-263, with `expedition`): the map's number is a word at `0x7E1F64` (low 9 bits; the town
  19, the mines' first map 41). The first mine map was mapped (69 places), its one door leading back; the gate at
  its top stays shut. A fight leaves the field still for a while after it ends (the fight watch's `after`), its
  command cursor needs one `up` (`first`), and crossing a map with fights every few steps runs out of a call's
  time (`heading`). Walking here takes steps of 40 frames: the place's bytes change only well after a push.
- **The events** (calls 264-280): each map's event places are in the cartridge, a table of 2-byte offsets into
  bank `0xC4` by map, 5 bytes a place (x and y in the party's tile numbers, then the event's address from
  `0xCA0000`). An event that is done returns at once on a flag (its first command `0xC0`, the flag's number with
  its top bit set, and an address holding `0xFE`); the flags are bits from `0x7E1E80` (the town's two done
  events' flags are set, the mine map's three are clear). The script's `events()` (branch `final-fantasy-6`) gives
  the map's places whose flag is clear, doors (an event that only loads a map, `0x6A`/`0x6B`) left out: on map 41,
  (42, 9), (42, 5) and (33, 22), offline and live. `expedition` with `events` walks to them first, but from
  `ff-u4` the walk to the first, through the mine's fights in steps of 40, used the whole call; from `ff-x5`
  (at the gate, (40, 8)) the party doesn't move at all. Spent at 280 of 280.
- **Next**: a walk to an event place that keeps its progress across calls (the nearest state reached, given back
  to go on from), as `legs` does for doors; or the walk from `ff-u4` to (42, 9) split over two calls.
- **Resumed (calls 281-305, a budget of 40 more, to 320)**: with `keep` (calls 241-280 count three walks of
  mine with steps of 8 and 16 frames, where the game needs 40: the record has them). From `ff-u4` the walk
  crawled (one tile in a call: every push of every branch may start a fight). From `ff-x5`, at the gate (40, 8),
  which had seemed stuck only because of those steps, `expedition` with `events` and steps of 40 reached (42, 9)
  in 2 seconds: a guard's page, and the gate opened. From there (42, 5): two more pages, and a fight began.
  Pressing `a` blindly through it lost it: the game went back to its title and the opening's narration (state
  `ff-k7` is after that; `ff-k6` stands before the fight, `ff-k4` with the gate open). Five codes more from the
  guard's page held against its picture.
- **Next**: the fight after (42, 5) is a boss's; `a` on its default target loses. A fight watch that notices a
  game over (the opening's narration said again) and stops, and a fight plan (a command and target chosen per
  turn), would get past it. 15 calls are left of the 320.
- **The boss** (calls 306-320, with the `fight` tool): `ff-k6` was saved mid-fight with the party nearly down, a
  loss whatever is pressed; `ff-k5`, at the second event place, is before it. The fight opens with a talk in its
  own window (about a dozen presses, slowly typed). The command menu: `0x7E88B3` is 1 while a fighter's command
  menu waits, 0 otherwise (found over two menu episodes and the frames between). A turn of `a`, `a`, `a`
  (the second command, its first beam, the target the cursor offers: the head) did 159. State `ff-m1` stands at
  the first command menu. The fight tool from `ff-m1` (that turn every time; the third beam as the other plan;
  the map's word as the room): 8 and 7 turns, then no menu for a minute each time, most likely another talk in
  the fight (or the party down, its word waiting): the tool then had no `idle` press. Spent at 320 of 320.
- **Next**: the fight tool with `idle` (`a` every 60 frames) from `ff-m1`; the picture of each try's end says
  what stood in the way. The talk warns against hitting the shell when the head withdraws.
- **The boss beaten** (calls 321-347; the owner raised the budget to 353): with `idle` the fight tool's first try
  from `ff-m1` played 8 turns and called it won, but pressing on brought back the opening: the fight was lost,
  and the room changed only after a word and a fade, later than the tool looked (fixed: `over_wait`). In battle
  memory the party's HP are words at `0x7E3BF4`, `0x7E3BF6`, `0x7E3BF8`, the boss's at `0x7E3BFE` (1600; a
  beam does about 159). From `ff-boss2` (the fight's start): the beam every turn with a heal (the beam list's
  third row) when the third member is below 20 lost (the loss seen this time, room 41 became 5); the beam and
  the heal in turn won, in 33 turns and 5 more heals. State `ff-boss4-won` after it. North of the gate's map,
  from (42, 4) a push up enters map 42 (state `ff-e2`, the party free at (86, 28)); its waiting place is
  (87, 12), sixteen rows up. 100 presses there said nothing: the walk is next. 6 calls are kept of the 353.

## Chrono Cross (PlayStation, SLPS-02364)

Parked for good at 238 of 300 calls (92 over the last two stretches) with a reader that reads the opening talk
right and no bar: the next talk is further into the opening dungeon than any exit found leads. The reader and its
dictionary are on the branch `chrono-cross-reader` (unmerged, opened as a draft for reference).

- **Load**: disc 1's `.chd`, pcsx_rearmed. On a PlayStation pad `a` is circle (confirm) and `b` cross. Naming:
  `left` takes the cursor out of the grid into the side menu, `down` three times is the confirm item.
- **The reader reads what is drawn.** Each message window keeps the sprites that draw its page in a list at
  0x80171C48 (a second window 0xC008 further on; the reader looks at four), 20 bytes a sprite: a textured
  rectangle (0x64) of 11 by 11, its colour 0 when not shown. How many are the page's is a u16 0xC8 before the
  list (the rest are left from the page before). The name row is drawn the same way, as the first row.
- **Glyphs in bit planes**: the page's characters are drawn into a 4-bit texture at video memory half-word 640,
  four to a place, each in a bit of its own; the sprite's palette (0x3E38 to 0x3E3B, each showing just one bit)
  picks it. So a sprite's picture is that bit of its 11 by 11 texels: hashed, and known by the dictionary
  `SLPS-02364.glyphs` (73 pictures from the opening talk). Kanji, names and filled slots come out as drawn: the
  code table of the first reader is dropped.
- **When a page is whole**: READER (0x80171B8C, the same offset in each window) is where the game reads the script
  next; the page waits for the button where it stands on 0x02 or 0x00 out of a slot (the word at READER + 8 is
  where it goes back to after a slot's string, far from it while in one). Said once that holds and the sprites
  have stood 6 frames, each window's page once.
- **Checked**: offline, the opening talk's 7 pages (both windows, names, the hero's name in a slot) read the same
  as their pictures. The first reader, which followed the typing, said 3 of the 7 in play this stretch, one twice
  with leftovers, and missed the window at the top of the screen.
- **The party's place**: s16 at 0x80077C32 (across) and 0x80077C34 (down), 90 to 130 a push of 26 frames, the
  camera turned (a push moves both); the facing at 0x80077C2A. Found with snaps a push apart (the floats
  place_find gave first didn't map). `explore` with `whole`, `grid` 64, `step` 26 (a step counts once it's over)
  and `diagonals` maps a room: 165 places of the walkway at `cc-v`, 526 of the stairwell at `cc-z`. It found no
  doors with `jump` 5, though the party walks out of both by hand: a room change here isn't seen as a jump.
- **The room**: u16 at 0x8006AFEE names the room (81 the gate room, 89 the walkway, 104 the stairwell; 7 for a
  moment in the fade between). `explore` with `room` 0x8006AFEE, `room_size` 2 finds the doors the place's
  jump doesn't (the walkway's into the stairwell, the stairwell's at its foot and its top, the gate room's).
  The gate room wants `step` 52 and a wait after `cc-b` loads before a push moves anyone (`cc-b3` is after it).
- **The loop**: the gate room of the opening talk (its round platform at the top of the stairwell's right-hand
  stairs is the same room, 534 places) has two ways out: its upper-left doors, to the rooms walked before
  (`cc-c` to `cc-u`) and on to the walkway, and the corridor at its foot, to the top of the stairwell. The
  walkway's one doorway leads into the stairwell's foot. No other door showed in any of the four rooms, and A at
  the platform's top brought no talk. The way on (an event, a lever, a door that wants a key) isn't found.
- **Fights**: none come at random (enemies walk the field). The field's own data at 0x80037E52 reads 1 on the
  field and 0 while a fight's code lies over it (`advance_through` with `differs` 1). In `explore` it also fires
  on a room's fade (16 false fights at `cc-v`): give `fight` `holds` (90 here) where fights are wanted, or leave
  `fight` out.
- **Where play stands**: the opening talk is one scene of 7 pages. The rooms walked after it have no talk; from
  the walkway (`cc-v`) the stairs up and the bridge lead round to the gate room of the opening talk. The next
  talk is further on, by a way not found.
- **States** (harness scratch): `cc-a` the naming screen, `cc-b` after the opening talk (`cc-b3` 90 frames on,
  the pad answering), `cc-v` the walkway, `cc-z` the stairwell's foot, `cc-z6` its top, `cc-z7` the gate room
  entered from there.

## Sakura Taisen (Saturn, GS-9037-D1)

Parked at 37 of 300 calls, for a wall in the tools, not the game. Its route: power-on, Start three times from
frame 3600, B on the disc-1 choice, then B every 240 frames through the opening (states st-b, st-c, st-d in the
opening's dialogue).

- **How it shows text.** Each page is drawn as VDP1 sprites, one a character, from glyphs it puts in VDP1's
  memory. Its line is in no encoding in work RAM, nor on the disc (searched in Shift-JIS and EUC-JP). What goes
  up as a page types are the sprite list's counters (in the 2 MB dump of work RAM, the command entries near
  0x165FF2 and 0x1661CE; per-character counters at 0x165052, 0x101FC2 and 0x168514). Its font (16x16, 1 or 4
  bits a pixel) was found neither in work RAM nor on the disc: likely packed.
- **The wall.** A script can read neither VDP1's memory (0x05C00000) nor VDP2's: mednafen_saturn gives the work
  RAM (2 MB, low then high, 16-bit words) and the save RAM, no memory map, no video memory. yabasanshiro
  wouldn't load then (it wants `libGL.so.1`, which the harness image has had since #170: worth trying again).
- **What would take it on.** A harness region for VDP1's memory (from a core that gives it), and a glyph
  dictionary over the sprites' glyphs (the `.glyphs` way), the sprite list giving the order. Yu-No, the next
  Saturn game, shows what reading a Saturn proves out: whether its text keeps codes in work RAM, and whether
  yabasanshiro now loads and what it gives.

## Shin Megami Tensei III: Nocturne (PlayStation 2, SLPM-65242)

Parked for good this round (2026-11-30): at 38, at 45 of 53, then twice more at 77 of 79 and 96 of 102, the
bar not met. The script reads the opening's event
pages and, since Persona 3's reader, choices and the window-up check (branch nocturne-bar); field messages read in
snaps but one was missed in play; the walks to the park and the hospital are unproven. Waypoints: n3-first-line
(the first page), n3-named-1 and n3-named-2 (after the opening's two name entries), n3-station-1 (the field
message after the opening), n3-station-2 (on the platform after the classmate's mails and name, in control).

- **Boot.** A memory-card check comes first with the cursor on "no"; "yes" starts the game without saving
  (nothing is written). The main menu ignores a press while it is still appearing: wait for it to settle.
- **The disc.** DDS3.DDT is a tree of 12-byte records over DDS3.IMG. Field packs (.LB) are entries of a
  16-byte header (kind, packed flag, index, size, a tag such as INF/BF/F1/F2, the unpacked size), packed by a
  scheme of six kinds of token on the top three bits of a byte: a literal run, a run of zeros, a run of one
  byte, a copy from a byte's distance back, a copy from two bytes' distance, and bytes each followed by a zero
  (low five bits a count; zero for a two-byte count after). Checked byte for byte against the loose copies.
- **Where scenes start.** A room's F2 (FLD2) is a tree of named nodes with a place, a turn and a scale:
  "01eve_NN" an event's place, run by the field script's procedure "RRR_01eve_NN" (RRR the room); "01d_NN"
  doors, "01pos_NN" places to stand. The hospital is field f014; in its lobby (room 001) the start is
  (0, 0, -450) and the first scene's place (event 603) is (-600, -100, 1548).
- **Text.** Two bytes a character, glyph = (first - 0x80) * 128 + (second - 0x80), in font/font0.fnt (Huffman-
  packed 24x24 glyphs: nodes of value, left, right; bits from the low end of 16-bit words; the pixel byte is a
  leaf's third field). The table is games/ps2/SLPM-65242.tbl. Names are in font/name_ent.fnt: the same up to
  glyph 454, and from 469 the first level of JIS X 0208's kanji in order.
- **Event pages.** The window at 0x0119EE00 keeps the message section (+4), the message (+0x2C) and the page
  (+0x3C); its page number turns within the press, so a page is said once it has stood 20 frames. Names: the
  lengths at 0x0127DBF8 and the names at 0x0127DC00, 16 bytes a person.
- **Field messages.** A field makes a message window of its own, with the event window's layout and its own
  copy of the field script's messages (pointers made absolute): an object in the game's list of objects at
  0x0054AC48 (nodes 0x14 bytes apart, a number then the object; at the station, node 9's object, 0x01448700).
  The script looks at every object there with the window's words. Found offline in snap n3-station-1; read
  there right, not yet in play.
- **The window's words are Persona 3's** (docs/engines/atlus-p3p4.md): the low byte of +0 is 4 while a page is
  up (2 or 3 while the window comes in), +0x34 0x101 on an event page (1 on the station's field window) and
  0x1FF while a choice waits; the choice is the next message in the section's table, said with the page under it.
- **In play (2026-11-30, from n3-named-2)**: the rest of the opening event (5 pages) and the classmate's mails
  at the station (8, with the name screen's default name kept: start, then yes) read as shown. The station's
  announcement, a field message shown on a dark screen before the mails, was not said, though the same message
  reads in snap n3-station-1 offline; no snap was taken while it stood, so why is open.
- **The wall**: after the mails the player has control on the platform; the park (event 602, two choices and a
  name entry) and the hospital (event 603) both need a walk. Two scenes and about 14 pages come before it,
  short of the bar's three and thirty.
- **Next**: a snap while the announcement stands (from n3-named-2, waits with `every`), to see why it isn't
  said; then a walk out of the station to the park (place_find, walk_to), which is the step that decides the bar.

- **The walk (2026-11-30): proven.** n3-station-2 is in room f011_001 (the platform; f011_002 is the arrival
  scene). The player is three floats x, y, z at 0x002E2230 in the room's FLD2 numbers, facing in degrees at
  0x002E2254. `walk_to` with `mover` 3d, `push` 30, `lag` 10 and the waypoints (-1179, -277), (-3832, -4) toward
  the door 01d_01 (-3827, 754) walks along the platform and stops on the ticket gates' scene's place to stand
  (-1347.3, -779.4), where the station attendant's scene begins: three times out of three. States: n3-gate-1,
  n3-gate-2 (the attendant's first page up).
- **The name screens.** The first (the hero's) wants typed names: four kana in the family name, one in the given
  name, start, one in the nickname, start, then yes. The second and the classmate's keep their default names:
  start, then yes. Look at each before pressing; a quiet wait for a saying ends a call there.
- **Why the bar was missed (twice in play).** The gates scene and the station's announcement are a field's
  window. In play, after its event, the event window keeps a page whose key doesn't stand, and the script
  returned at it every frame (first at a page it had said, fixed in 75b185a; then at a page standing fewer than
  STAND frames), so the field's window was read late (about 1,000 frames) or not at all. Fixed on this branch,
  unproven in play: the loop never returns; each window is looked at every frame (a test of a turning key).
  Still snaps can't show this: a reader run over one snap starts with nothing said.
- **The opening's choice** wasn't said in play either; no snap caught it, so why is open.
- **Next, if taken up again:** one run from n3-first-line with this script (about 45 screens over the opening, the
  platform and the gates; 20 calls and some margin), a snap while the announcement stands to check the fix first.
- **In play (2026-12-05, record 96 to 119 of a ceiling of 136): the window fix works.** One run from n3-first-line
  with this script, the route replayed to n3-gate-1 and the attendant's talk pressed on: 36 said screens, all 36
  agreeing with the rows read off the pictures, the gates' field window said on time. But the pictures show two
  places, not three: the white vision (23) and the station (13; the mails by the ticket gates, the platform and
  the gates are one station seen from different spots). The station's announcement was still not said.
- **The way out isn't found.** After the attendant's yes/no (state n3-gate-choice; "no" gives two more pages,
  then control: state n3-gate-done), `walk_to` toward the door 01d_01 (-3827, 754) runs into the wall of ticket
  machines (stopped near (-2333, -539) and (-2131, -801)). The path to the door wants the room's FLD2 read
  offline first (its nodes and the way the earlier walk took), then one walk and a look.
- **Harness note:** PCSX2 segfaults inside `load` (exit 139, no message) when the BIOS isn't mounted: the file
  in the harness's system/pcsx2/bios is a placeholder, and RomM's bios/ps2 file is mounted read-only over it.
  Booting from power-on and loading a state both need it. Six calls went to finding that.
- **Next:** read f011_001's FLD2 for the way to the door, walk out to the park (event 602) and save a state there;
  then one bar run: load n3-first-line, replay to that state, the park's pages, compare (about 8 calls).

## Tools to build when needed

- **A proportional-font reader from video memory.** For a game that draws its text a character at a time into
  fresh tiles, in a font of varying width, and keeps no page in memory: read the window's pixel rows from video
  memory (lib/gbtiles.lua gives a Game Boy's tiles), cut the glyphs at blank columns, fingerprint each, and look
  them up in a dictionary (the `.glyphs` way, from whole tiles to cut glyphs), saying each unknown glyph with
  its picture so the dictionary is quick to build. Kaeru no Tame ni Kane wa Naru draws so, but keeps its page
  unpacked in work RAM, so it didn't need one. Build it as its own pull request, with synthetic tests, when a
  game does.
