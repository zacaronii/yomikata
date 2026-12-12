# Games begun and parked

What was found in a game that was begun and not taken to its bar, so that it can be picked up again without
finding it twice. Addresses and codes only: no lines of the games' text, no names. A state's name is one kept in
the harness's scratch (`states/`), where it may or may not still be.

## Grisaia no Kajitsu (PSP, ULJM06232)

- **Blocked by the core (2026-12-05, 4 of a ceiling of 80):** on its first boot disc 1 installs data and then
  asks for disc 2; `b` doesn't skip it. `load` with `discs` writes the two discs' playlist in scratch, but PPSSPP's
  libretro core doesn't open a playlist (the harness's process died inside the load, with nothing said), so it
  has no way to change the disc, and the install can't be answered.
- **What's known:** the reader would be a memory one: the entry's hook shows the text in memory as Shift-JIS with
  half-width katakana standing for hiragana (its remap table is in the entry) and `$t…@` tags; the script is
  packed on the disc.
- **Next:** a core or a build of PPSSPP that changes UMDs, or the installed data made some other way; not before.

## Fire Emblem: Rekka no Ken (Game Boy Advance, AGB-AE7J)

- **One run tried for the bar (2026-12-05, record 61 to 64):** `load` fk-a, `script_try`, `replay` to fk-e (the
  route goes through fk-a): 30 pages said, every picture whole, but over two places by the pictures (the yurt, 16
  with its close-up; the first map's tutorial, 13) and one dark screen before them. The check before (33 of 33)
  came from two stretches and counted the tactician's profile, a screen of questions, as a scene.
- **Why parked:** the tutorial's talk ends at fk-e; the next place is past the first battle, which the tutorial
  plays by moving the cursor onto units and enemies, not by pressing on.
- **Next:** the battle played with `fight`-like steps (the tutorial says each move), or a later chapter's talk
  reached that way; then one replay from fk-a through it.

## Policenauts (PlayStation, SLPS-00215)

- **Looked at again (2026-12-05, 2 of a ceiling of 80):** state pn-4 (34,719 frames from power-on on disc 1's
  file, the playlist's first disc) stands in the first room: a desk under the command cursor. The story goes on
  by pointing at things, each a page of comment in the same room, and which of them leads on isn't known. Parked
  at once rather than hunted for, as a game led by its hotspots. The script reads the room's pages (16 checked
  before).
- **Boot:** the console's Japanese BIOS mounted read-only (the core's own stands black for Memories Off).
- **Next:** the room's hotspots from the scene's block (its program lists what each spot starts), then the one
  that leads out, before any more calls.

## Moonlight Syndrome (PlayStation, SLPS-01001)

- **Where it stands (2026-12-05, 27 of a ceiling of 80):** the script (games/ps1/SLPS-01001.lua, unchanged) says
  the prologue in play: 22 sayings over four places (a street by a stone wall, a street of trees, a man under a
  light, the school's gate at night), short of the bar's 30.
- **Boot:** the playlist in the library, `disc` 0; the console's Japanese BIOS mounted read-only (the core's own
  stands at a black screen in Memories Off; this one was run with it). START skips the film; NEW GAME.
- **The way:** the prologue alternates talk with side-view walks: at the first walk `right` doesn't move, `left`
  leads on (a choice: the first answer); at the second, `left` again, through a park to the school (a short film
  and the title card). In front of the gate (state mls-gate) `up` brings a choice whether to turn round: the first
  answer shows the road behind and comes back to the gate; the second gives a line and control again; `up` then
  brings the same choice. `right` doesn't move; `down` walks away from the gate.
- **Next:** what the gate scene waits for: perhaps a press at the gate itself, or a walk along the fence with a
  picture every step. States: mls-title, mls-walk-1, mls-walk-2, mls-title-card, mls-gate.
- **With `exits` (2026-12-05, 29 to 31):** from mls-gate every way ends at the building's door and none changes the
  place: the gate isn't a way out to find but the story's choice, which comes again at the door with `a`.

## Gensou Suikoden II (PlayStation, SLPM-86168)

- **Where it stands (2026-12-05, 38 of a ceiling of 80):** the script (games/ps1/SLPM-86168.lua, unchanged) says
  the tent's talk in play: 14 sayings, all in the brigade's tent at night (the friend's talk, the sleep prompt,
  the attack's first lines). One place; the bar wants three.
- **The way:** power-on, START skips the film; at the title START then **up** (the cursor opens on CONTINUE,
  which asks for a memory card's save), `a` on NEW GAME; the name entry starts empty: `a` enters あ, `up` wraps
  to the bottom row, `right` three times to 決定, `a`, then はい; "load the first game's data?" stands on いいえ:
  `a`. The story opens in the tent (state gs2-camp, gs2-tent); outside is the camp at night (gs2-camp-out).
  Walking back into the tent brings the friend's prompt with two answers, going out or sleeping (`down`, `a`
  to sleep);
  then the night attack (state gs2-attack: the party notice up).
- **Stuck:** after the attack's lines and the notice, the hero has control in the tent but `down` at the bottom
  edge doesn't take him out (tried at the left, middle and right of the bottom row). Whether the exit moved, or
  something in the tent must come first, isn't known.
- **Next:** a picture after each single step along the tent's bottom edge, and the party's place in memory
  (two snaps a step apart), to walk out with `walk_to`; then the camp under attack and the flight are new places.
- **With `exits` (2026-12-05, record 40 to 58):** from gs2-attack (after the notice is closed) no way out from where
  the hero stands, nor from the bottom edge left of the table; one step right along the bottom and then down
  fades out (state gs3-exitc-down: 7 calls, where pushes by hand had found nothing in 10). Outside, the burning
  camp: five pages of the captain and the friend (to flee by the east forest to the mountain path), then control
  (state gs3-camp-fire). The camp scrolls, so no way changes the place within 900 frames; east a fire and a tree
  stand in the way, and from a little further up the way east reaches a soldier of the camp, whose one line comes
  again at each press. Sayings in all: 14 in the tent, 5 at the burning camp.
- **Next:** a walk round the camp to its east edge (the party's place in memory and `walk_to`), not more pushes.
- **With `explore` (2026-12-05, record 58 to 69, parked at half of the 22 left):** the party's place is
  0x80023862 (x) and 0x80023864 (y), s16 pixels, the first of a list of objects; `place_find` with `cursor` picked
  0x8000E23A, which isn't it (found by comparing two earlier snaps offline). `explore` with `grid` 16, `whole`,
  `step` 24 (12 frames from a standstill move half a cell and round back, so only 9 cells were found) mapped the
  whole camp and the forest east of it: 600 cells, columns 0 to 40, rows 2 to 42. Its only doors are three
  tents (cells [12, 33], [23, 26], [26, 36], pushing up). East ends at [39, 32], where a young soldier stands
  in the forest path and says one line at each press. The top is [20, 2] (state gs5-top), where pushing up
  was not tried.
- **Next:** from gs5-top, a push up held long, with a picture after the fade (a door whose fade outlasts a push
  isn't seen as a door by `explore`). Then the unvisited tent at [23, 26]. Then whether something must be done
  (the friend, the captain) before the soldier gives way.
- **2026-12-11 (record 69 to 71 of 80):** two calls lost to a load of gs5-top, a state that was never saved (`explore`'s
  `keep` writes one only when it stops on time). Not tried, then: a push up held long from the camp's top (cell
  [20, 2]). With 9 calls left, no bar run fits; parked. Next time, walk to [20, 2] with `walk_to` on the party's place
  (0x80023862, 0x80023864) and save a state there first.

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
- **Out of the station (2026-12-05, record 119 to 129 of 136).** `explore` from n3-gate-done with the floats at
  0x002E2230 and 0x002E2238, `grid` 100, `step` 30, `stick`, `to` the door's cell [-38, 8]: reached in one call
  (72 cells, past the ticket machines). It ran with the harness's `--call-seconds` raised, since PS2 pushes are slow.
  At the exit stairs (state n3-exit) the "go outside?" field message was said in play. Its yes/no
  choice (cursor on yes) was not said, the same gap as the opening's choice. Yes leads to the city map (state
  n3-city), the park the green just north of the station. Stopped there with 7 calls left: the park's pages, two
  choices and a name entry, snap_lines and compare would have used every one.
- **Next (about 10 calls):** load n3-city, script_try, the city map's place (`place_find`; whether it is the
  floats above is not known), walk or explore into the park, a look, the park's pages paced on sayings with a look
  at each choice and the name entry, snap_lines, then compare with the earlier run's 36 screens (the same script,
  nocturne-bar 267ac3c).
- **The park (2026-12-05, record 129 to 139 of 145).** On the city map the place is the floats at 0x002E2760 and
  0x002E2764 (a push right moves the first by about 136 in 20 frames). Green marks are people ("talk"); the park's
  way in is the red mark on the road west of it: from n3-city, the stick up for 60 frames (the label turns to the
  park's name between about 50 and 75 frames; past 100 it is the next district), right for 20, and "go inside".
  Inside, one field message ("nobody here", in effect) and the game puts you back on the city map. The scene
  (event 602) didn't start from this way in. That message wasn't said either: with the choices, the
  second field window this script misses in play.
- **Next:** find event 602's trigger offline (the park's field and its rooms in DDS3, as for the station's door)
  before any call. Then fix the reader for the city's field windows, checked on a snap of that message, before a
  bar run from n3-first-line.
- **Event 602's trigger, found offline (2026-12-05, no calls; `yomikata dds3`, branch dds3-lb):** the field script
  f015.bf's procedure `006_01eve_04` pushes 602 before its call, so the scene is run from field f015 (the park: its
  script also holds the "nobody here" message), room 006, node `01eve_04`, at (-4200, -100, 850) in the room's FLD2
  numbers, its place to stand `01pos_04` at (-4200, 0, 650). Room 006's doors: `01d_01` (1487, -100, 0), `01d_02`
  (-7200, -100, -2750), `01d_04` (-10450, -100, -4200), `01d_06` (-9000, -100, -5650), `01d_07` (-5400, -100, -5650).
  Not yet known: which entrance on the city map and which rooms lead to room 006 (the field's warp table, F015.WAP,
  or the script's door procedures).
- **The way in (F015.WAP, offline):** the warp table's first block is the field's entrances from outside, 0x64 bytes
  each (the room as a word, then the place to arrive at): entrance 0 room 17, 1 room 2, 2 room 5, 3 room 9, 4 room
  12, **5 room 6 at `01pos_12` (-4200, 0, 805)**, 6 room 0, 7 room 1, 8 room 0. Entrance 5 puts the party on event
  602's node. Door records follow (the door's node, its model, the room it leads to, the place to arrive at); doors
  into room 6 come from several rooms. `006_01eve_04` runs event 602 behind a check of story flag 1105, and
  `006_start` checks flag 1088. Which city-map spot uses entrance 5 isn't known (the city map's own data wasn't
  found); the west gate gave "nobody here". The east gate, the park's other red mark, is the first thing to try.
- **The reader's field windows:** no snap holds the missed message ("nobody here") or the unsaid yes/no choice (those
  steps took pictures, not snaps), so the fix can't be checked offline. In the next session, a snap while each
  stands, then the fix, before the bar run.
- **The east gate (2026-12-11, record 139 to 148 of 158, parked at the half line):** from n3-city the hero keeps to
  the city map's roads. Up 60 frames from the start reaches the west gate ("go inside" up; a push right goes no
  further: the road through the park isn't walked). Right 140 frames along the south road, then the stick up-right
  70 frames, brings him onto the middle road just east of the park; pushes left (even tilted up) follow the diagonal
  road back down instead of reaching the east gate, and `a` there does nothing. Not found: where the east gate's
  "go inside" stands. The city map's own data (its places and gates) wasn't found offline; finding it, or the
  hero's map coordinates at each gate, comes before more pushes. No field window came up, so no snap for the
  reader's fix either (n3i-in-* are the city map).

## Final Fantasy VI (Super Famicom, SFC-0ACC8D36)

Parked at 111 of its 300 calls, resumed and parked again at 153 and at 180, and again at 220 (a stretch of 60,
for the event finder's first real test, stopped at 240; 20 left unspent): the reader now says the opening's
pages, but the next talk is past the mines' fights, further than the calls went.

- **Core**: bsnes_mercury_balanced. HiROM: a script reads the cartridge at `0xC00000` + its file offset.
- **The text** is never in work RAM. A 24-bit pointer at `0x7E00C9` (low), `0x7E00CA`, `0x7E00CB` (bank) walks the
  script in the cartridge as a page types (found with `trend` up over one page's typing; the opening's talk is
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
  pushes with a snap after each, read outside the harness; `place_find` with `cursor` gave other words). `explore` on them, with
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
- **The scene found, and parked at 375 of 383** (calls 354-375; the budget raised to 383 for this stretch):
  - **The event place, offline:** map 42's only event place is (87, 12) (CA+0x29F63). It opens with
    `C0 01 80` and a return: `C0 nnnn addr` jumps to `addr` (a 0xFE return) when the flag is set, the top bit of
    `nnnn` asking for set. Checked on the mine guard's event (flag 0x12C), clear in the snaps before its page and
    set in every one after. Flag 0x001 was clear, so the event was still to run.
  - **The way, offline:** the map's layout is in work RAM at `0x7F0000`, 256 bytes a row, in the party's tile
    numbers. Floor tiles walked: 0x92, 0x96, 0x9A, 0x9B, 0x0D, 0x0E, 0x1D. 0x86 is a wall, and the event's own
    tile is 0xB0, the only one on the map. From (86, 28): left, up 4, left, up 1, right 3 to (87, 22), then
    straight up column 87. One push is `hold` 12 + `wait` 28 and moves exactly one tile.
  - **Fights on the way:** random fights come every few steps. `steps` with `fight` (0x7E0002 differs 0xFF,
    `holds` 30, `begin` 20, `first` up, `after` 60) plays them through and walks on. The push that brings a fight
    brings no move, so give one push more. `expedition` ran out of time on this walk and used to throw it away
    (fixed: it now stays where it got).
  - **The battle byte:** `0x7E0002` is 0 in a battle (the boss's and a random one) and 0xFF on the field and in a
    field event. It needs no second mode.
  - **The scene:** stepping onto (87, 12) starts it. The reader says its first page live, then the scene goes
    into the battle engine (a scripted battle, which the fight watch rightly plays through; battle text isn't
    what the reader reads). After it the party is in the house where it wakes. 80 presses there (with pictures)
    said nothing and showed no window.
  - **States:** `ff-e4` at (87, 22), `ff-e5` at (87, 13), `ff-e6` after the scripted battle, `ff-e7` in the house.
  - **Open:** whether the waking talk played during the presses after the battle (no pictures were taken then)
    and the reader missed it (it has missed live pages before), or whether it waits for a walk to someone in the
    house.
  - **Next, offline first:** run the reader over the house snaps (and that run's step snaps, if kept) to settle
    it; then the house map's event places from the C4 table, as with the cave. The bar needs 19 more screens; 8
    calls are kept.
- **The house (2026-12-05, record 367 to 380 of a ceiling of 407).** From `ff-e7`, `events` gives two places
  still waiting: (66, 35) and (79, 17). Walking toward the first got the hero out of bed at once (she stands by
  the old man at (63, 28)); right then `a` beside him says nothing. Reaching (66, 35) (the room below, by the
  fireplace) said nothing and showed no window. Toward (79, 17) the walk stops at (68, 28), and the back door of
  the upper room, one tile left of there, doesn't let her through with `up`. Nothing was said all stretch.
- **What that suggests:** the waking talk most likely played in the presses after the scripted battle, unseen
  (as the note above feared), and the house now waits on something the two places alone don't start. (79, 17)
  is past the back door.
- **Next, offline first:** the two places' events in the cartridge (CA + their addresses, as with the cave):
  what each checks before it runs, and what opens the back door. Then a run from `ff-e6` with pictures every few
  presses to see whether the waking talk is there and whether the reader says it.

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

## 428: Fuusa Sareta Shibuya de (PSP, ULJS00219)

- **Where it stands:** the script (games/psp/ULJS00219.lua) reads the story's page by the scene's script in memory,
  the script's place found by the object that holds it wherever the heap puts it; checked on 19 snaps of the first
  scene. Runs from k428-story took the first protagonist's 10:00 block: Hachiko square (the photos cut between
  shots of it), the police control room (a second place, state k428-control-room), back at Hachiko, about 120
  pages in all. Record: 74 calls (54 before 2026-12-05, ceiling 94 that day).
- **What 2026-12-05 found:** the block's first choice (state k428-choice-1) comes with three guide pages (each
  closed with ○ = a); then the cursor is on A, and down then a picks B (B goes on; A untried). After B, 33 more
  pages at Hachiko (state k428-kano-b1). START there turns on auto-play and starts a guide on it (four pages, a
  each); START again turns it off. After that, a press made no new page in 900 frames (two calls): not looked
  into. Start from k428-kano-b1 and don't press START.
- **Why parked:** half of the day's ceiling went without a third place: the block stays at Hachiko for well over
  100 pages, and no other protagonist is offered yet.
- **Next:** find the third place offline before more calls: the flowchart (to.flo, plain) and the scene script's
  place commands say where the block leaves Hachiko and where the time chart opens. Then a bar run from
  k428-control-room (the control room, Hachiko, the third place), compared with scrolls (the window keeps rows).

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

## Eiyuu Densetsu: Sora no Kiseki the 3rd (PSP, ULJM05353)

- **Where it stands (2026-12-05, 21 of a ceiling of 36, parked at the half line):** the script games/psp/ULJM05353.lua on the branch
  sora-3rd-reader (SC's reader at this game's places, found offline; kept off main until verified)
  reads in play. One session from sk3-opening: 41 sayings over
  the airship's party hall, each matching its picture, speakers too. One place, not three.
- **The places:** the windows' word 0x08BD5C14 (a pointer to the window's object while a window is up, else 0); the
  object keeps the page at +0x64 (start) and +0x60 (end) in the line's copy, 0x18 bytes earlier than SC's. The scena
  word 0x08BFE138 and the names word 0x08C7334C (record 1's name at +34, as SC's). Found by comparing eight snaps with
  a window up against seven without (`contrast`'s way), then the object between pages.
- **The way:** from sk3-opening, wait for the first saying (about 3,200 frames of the fly-by and the title), then `a`
  paced on sayings (`until` a saying, limit 600, `said.after` 60, as SC's bar). The talk in the hall is 39 pages,
  then a quiet stretch (state sk3r-hall), two more thoughts of the masked gentleman, and a second quiet stretch:
  his line says the private room is past the deck, so the player likely has control there.
- **Next:** one session from sk3-opening (the bar must be one run): replay to sk3r-hall with `said`, press on through
  the two thoughts, then walk across the deck toward the private room (a new place) with a look at each stop, then
  a third place and snap_lines and compare. About 10 to 12 calls.
- **Tried (2026-12-05, record 21 to 29 of 36, stopped):** one session from sk3-opening replayed to sk3r-hall with the
  script (the 39 pages said again), then the two thoughts and control in the hall (state sk3s-control). `exits` in eight
  ways, 300 frames each: none leaves the hall. The way down ends at a red carpet with a dark doorway past its right
  end. Pushes down, then down and right together, then right moved nothing visible; the left stick moved nothing at all
  (this game takes the d-pad). The hall's door wasn't found; stopped with 7 calls left, too few for two more places
  and the comparison.
- **Next:** the hall's exits from the map's data offline (data_3rd's map files, or the scena's door events), or
  `place_find` with `cursor` and `explore` (it lists doors) from sk3s-control; then one session for the bar.

- **The way out, found offline (2026-12-05, no calls; `yomikata ed6`, branch ed6-scena):** the scena loaded in the hall
  is the airship's event map E1110, one map for all its rooms (so `exits` sees no change). The party guests stand
  around x 0, z -10000 to 22000 (the host at the stage, z about 21500). No trigger borders the hall. Trigger 1, a box
  x -5500 to 6000 at z about -101500, runs a story scene: guards say no one passes, and likely a fight. Trigger 0,
  z about -141500, runs a function with no text (probably the stairs to the top floor and the private room).
  Triggers 4 and 5 say "not the way to the venue"; the hall's own two are switched off (flag 64).
- **Then (record 29 to 32 of 40, stopped):** one session replayed to sk3s-control with the script, then `place_find`
  with `kind` s32 (pushes of 20 frames on the d-pad): no position, only counters moving by 1 or 2. Either the party's
  place isn't kept as 32-bit integers, or so short a push doesn't move it (the earlier walks moved nothing visible
  either). Stopped with 8 calls left: too few for the walk, the guards' scene, a likely fight, a third place and the
  comparison.
- **Next:** the party's place offline, from the actors in snaps taken a long walk apart (the hero's object near the
  people's list), or `place_find` with floats and longer pushes (60 frames); then `explore` to trigger 1's middle.

- **The hero found and the hall left (2026-12-11, record 32 to 42 of 48, parked):** the party's place is a float pair
  in metres in the characters' array (objects 0x300 apart; the guests' starting places from the scena turn up there):
  x at 0x09F15B10, the ground axis at 0x09F15B14 (found offline from two hall snaps, the hero's slot the one that
  moved). The hall's way out is the red carpet's stairs going down: on stairs a 24-frame push barely moves the
  ground axis, so `explore` took them for a wall (73 cells, x -8 to 13, z -1 to 8). Holding down 300 frames takes
  the stairs and starts a short scene (three of the gentleman's thoughts, said in play), then control in a corridor
  below (a new place by the pictures). `explore` with 48-frame pushes then walked to (2, -104), across trigger 1's
  box (z about -101.5): no scene started, nothing said, so trigger 1 isn't live yet (its flag). Two of the hall
  actors are a waiter's talk (function 77) and locked doors (107).
- **Next:** read trigger 1's and trigger 0's functions for the flags they check, and which story step sets them
  (offline, the ed6 tool); then one session from sk3-opening: replay to sk3s-control, down the stairs, the corridor,
  the trigger that's live, snap_lines and compare.

## My Merry May with be (PSP, ULJM05603)

Parked at 14 of 26 calls (record), with the reader nearly done: games/psp/ULJM05603.lua on the branch parked-mmw
(wip). 2026-12-05: two calls (a load and a look at the boot) before the earlier park was noticed.

- **The engine**: Steins;Gate's (5pb's PSP engine). The scenes' script is plain Shift-JIS in
  `PSP_GAME/USRDIR/FILES/SCENE00.AFS`…`SCENE05.AFS`, with the same marks: %K a wait, %N a row, %P a page,
  %O and a number a pause, %S and a number a speed, %FS…%FE a set-apart stretch, 【speaker】, {base}[reading].
- **Route**: power-on to the title in about 4 waits of 240 frames (then the opening film plays); Start, then
  the menu (New game, Continue, Appended story, System data, Special) with New game first; ○ starts the story,
  with no dialog. State `mmw-a` (the title, after the film).
- **Memory**: the page as typed gathers at 0x08A49B5C, after 16 bytes of 0xFF. Each sentence is added whole as it
  begins to be typed, the whole scene's text, emptied at a new scene. The line being typed has its length at
  0x08A492EA and the characters typed at 0x08A492F2 (16-bit), equal once it is drawn. Build words: 0x08804108,
  0x08880000.
- **What the bar runs found** (no compare spent on them):
  - Said as the page grows: voiced lines type far slower than any fixed wait (part-typed 500 frames on). After a
    pause, the next sentence is added before it is drawn.
  - Said once the counters show a line typed out, from a queue of the sentences added: the voiced scene by the
    river and the narration's first lines matched their pictures, 15 of 15. In the full-screen narration that
    follows, each saying came one sentence early, from a pause inside a sentence on, as if the counters finish
    twice.
- **Found offline later (2026-11-29, no calls)**: in the bar run's narration snaps (`mmw-g-said-*`, 150 frames after
  each saying), the first sentence of each page was said right (g-said-18, -23); from the sentence after a press on,
  each was said one early until the page turned. At g-said-15 and -20 the counters stood equal (LENGTH == TYPED)
  while the sentence just added wasn't drawn yet (no prompt arrow; the next picture has it after a blank row), and
  the page buffer ended in a pause mark (`%O030`) after the newest sentence. So the counters read "typed out" during
  the pause before a sentence is shown, and the queue moves one ahead. Likely fix: don't count a completion while
  the buffer ends in a pending `%O`; to confirm, watch the counters and the buffer's tail through such a pause.
- **Why not yet**: the only state is the title (`mmw-a`); the narration is about 280 sayings in, and the prologue's
  save prompt soon after it. Replaying there is about 5 paced calls before any watching: more than the 8 left.
- **Next**: `watch` 0x08A492F2 with 0x08A492EA beside it through a narration stretch with an %O pause, then say a
  queued sentence only if it was added before the typing it completes began.
- **Careful**: the prologue ends in a prompt to write the system save data, and the paced ○ presses accepted it
  (`SAVEDATA/ULJM05603SYSTEM_DATA` in scratch's system folder; deleted afterwards, so power-on is as before). Stop
  a paced run at the first `until` that runs out instead of pressing on.
- **Checked again offline (2026-12-05, no calls): the pause theory doesn't hold.** In g-said-15 and -20 the page
  buffer ends in a wait and a row break (`%K%N`), not a pause mark, with the counters equal. What the run shows is
  sayings in pairs 18 to 24 frames apart right after a press (frames 86541/86559 and 86875/86899): the counters
  finish twice around a press, the first time without a line typed. A fix to try: count a completion only after the
  counters have stood typing (some typed, fewer than the length) for a few frames in a row. It needs a watch of the
  counters frame by frame around a press in the narration (`steps` with `every`) before a bar run.
- **Why parked again:** the narration is about 280 sayings in; the watch, a fix and a bar run with that many screens
  to read don't fit the 12 calls left with margin.

## Tales of Symphonia (GameCube, GTOJAF)

Parked at 55 of 80 calls (2026-12-12): the reader works in play (branch `symphonia`, merged); out of the classroom
and into the school's hallway, whose way on wasn't found.

- **The way:** disc 1 (dolphin_libretro.so, `dolphin_main_cpu_thread` disabled). The title's menu shows after the
  film; START during the film brings it back, and `a` on NEW GAME only once the menu has settled. Then settings
  pages, each answered with `a` (battles set to Auto: `up` first). The prologue's captions over the map
  (state `tos-first`), then the classroom's talk, pressed on with `a` (each page waits).
- **The page:** a buffer at a fixed place, 0x806A1478, holds the talk's page as shown (Shift-JIS, names filled in,
  a tab and 4 bytes a pause, 0x02 and a byte a code, 0x0C a page of the same message); the speaker's name at
  0x806A1460. The prologue's captions come from a timeline of their own (a table at 0x801EF658) and aren't read.
- **In play:** 25 pages of the classroom said, each matching its picture. Then control in the classroom (state
  `tos-class-free`): the hero is at 0x802BA908 / 0x802BA910 (floats).
- **Offline:** the map files (MAP/isa_i06.bin, the classroom) are Microsoft CAB archives, LZX compressed; the
  scenes are in EV/sce_*.afs (AFS, each entry compressed). No door or trigger was read from them.
- **Walking, 2026-12-12 (record 33 to 55):** the stick works (Custom Robo's way, the same core): the earlier pushes
  were too short and the floats at 0x802BA908 / 0x802BA910 aren't the hero. `place_find` with 120-frame pushes gives
  his place at 0x80E56F94 (x) and 0x80E56F9C (z), about 6 units a frame. The d-pad doesn't walk.
- **The way so far:** from `tos-class-free`, the classroom's door is at its back left (up-left from the start); reaching
  it starts the friends' talk at the door and the party's forming (state `tos-door` at the talk's start, `tos-party`
  after it, control by the door, after a tutorial in green system windows). Left from there is the school's hallway
  (a new place by the pictures, no one in it). Its far end has a passage to the right (up-right) that stops in a
  doorway; `exits` there (8 ways, 300 frames): none. Toward the camera and the far end's left: walls. The door on
  the hallway's right near the camera goes back into the classroom.
- **Next:** the school's exit offline (the map files are CAB/LZX: a decompressor in the tools first), or `explore`
  of the hallway with longer pushes from `tos-party`; then one bar session from `tos-first` (the classroom's talk,
  the door's talk, then two more places outside).

## Another Code: Futatsu no Kioku (DS)

Parked at 16 of 80 calls (2026-12-11): the text is found, what points at the page shown isn't.

- **The way:** power-on, about 4,800 frames of the opening film (captions), START at the title, `a` on はじめから
  (the top answer): the narration on the boat (state `anc-first`). Pressing `a` goes on; the DAS asks for a touch
  on its ring: `touch` at (0.0, 0.81) held 60 frames. Then the DAS's own window pages, a flashback, and the talk with
  the captain on the boat (state `anc-boat`).
- **The text:** plain Shift-JIS in the code overlays (overlay9/*.bin), loaded with them: each scene's lines in a pool
  of strings with marks (`%w(n)` a wait, `%r` and `%h` a new caption line, `%k`, `%e` the end, `%m(n)`, `%o(n)`),
  a table of the strings' addresses before them, and the same lines again in a second pool split by `%k%h`.
- **What wasn't found:** in the narration, a word in the overlay's own data counts the page (0x02168E48: 1, then 2,
  a table at 0x02168A4C), but it is the overlay's, at a place that changes with the overlay. In the talk, nothing
  in main memory moves with the line shown: no pointer, index or offset (checked three snaps a page apart). The
  script's place is likely in the DS's fast memory (DTCM) or registers, which snaps don't hold.
- **Next, if taken up:** a snap of DTCM as well (the harness's regions), or reading the caption's glyphs from video
  memory; both cost more than the reading-heavy games still open.

## Tools to build when needed

- **A proportional-font reader from video memory.** For a game that draws its text a character at a time into
  fresh tiles, in a font of varying width, and keeps no page in memory: read the window's pixel rows from video
  memory (lib/gbtiles.lua gives a Game Boy's tiles), cut the glyphs at blank columns, fingerprint each, and look
  them up in a dictionary (the `.glyphs` way, from whole tiles to cut glyphs), saying each unknown glyph with
  its picture so the dictionary is quick to build. Kaeru no Tame ni Kane wa Naru draws so, but keeps its page
  unpacked in work RAM, so it didn't need one. Build it as its own pull request, with synthetic tests, when a
  game does.
