# Games begun and parked

What was found in a game that was begun and not taken to its bar, so that it can be picked up again without
finding it twice. Addresses and codes only: no lines of the games' text, no names. A state's name is one kept in
the harness's scratch (`states/`), where it may or may not still be.

This is the one list of such games: a game parked or stopped short of its bar is added here when it is parked,
not only in a handoff or on its branch.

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
- **Played offline (2026-12-24, 0 counted calls, fk-e saved live on mgba c840f305, today's core):** the
  tutorial plays by cursor. From fk-e, dismiss the page and wait about 150 frames (presses while a window closes are
  lost), then left 5 and `a` moves Lyn; up beside the brigand and `a` offers the attack; up 2, left 3 is the heal
  tile; down, `a`, `a` uses the vulnerary. The reader says each tutorial page (about 20 more, one map). The turn,
  the enemy phase and the boss still lie before any third place: the 15k offline cap ran out first.
- **Next:** script the rest of the chapter's moves offline (end turn, the boss) in one long `steps` route, then
  two rehearsals from fk-e; the cart save changed after the states, so pin it if the route saves.

## Policenauts (PlayStation, SLPS-00215)

- **Looked at again (2026-12-05, 2 of a ceiling of 80):** state pn-4 (34,719 frames from power-on on disc 1's
  file, the playlist's first disc) stands in the first room: a desk under the command cursor. The story goes on
  by pointing at things, each a page of comment in the same room, and which of them leads on isn't known. Parked
  at once rather than hunted for, as a game led by its hotspots. The script reads the room's pages (16 checked
  before).
- **Boot:** the console's Japanese BIOS mounted read-only (the core's own stands black for Memories Off).
- **Next:** the room's hotspots from the scene's block (its program lists what each spot starts), then the one
  that leads out, before any more calls.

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
- **2026-12-12 (record 71 to 80 of 95, parked):** from gs3-camp-fire, `walk_to` on the party's place toward the top
  stops at (320, 424) among the tents (state gs7-top is there, not at the top: misnamed). `explore` with `to` reaches
  the top cell [20, 2] (state gs7-top2): a dark cliff, and `up` held 600 frames there changes nothing. `explore` to
  the unvisited tent [23, 26] and `up`: inside, a burning storage tent with no one in it (state gs7-tent3 at its door);
  `a` there says nothing. So the camp's places are the brigade's tent, the burning camp and this empty tent: the
  third has no text.
- **Next:** the soldier at the east path's end [39, 32] is the likely way on: what lets him give way (talking to the
  captain or the friend in the camp first, or a choice in the tent's talk). Each try is a call or two from
  gs3-camp-fire with `explore` `to`.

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

## Tales of Symphonia (GameCube, GTOJAF)

Parked at 63 of 85 calls (2026-12-12, second time): the reader works in play (branch `symphonia`, merged); out of the classroom
and into the school's hallway, whose way on wasn't found.

- **The way:** disc 1 (dolphin_libretro.so, `dolphin_main_cpu_thread` disabled). The title's menu shows after the
  film; START during the film brings it back, and `a` on NEW GAME only once the menu has settled. Then settings
  pages, each answered with `a` (battles set to Auto: `up` first). The prologue's captions over the map
  (state `tos-first`), then the classroom's talk, pressed on with `a` (each page waits).
- **The page:** a buffer at a fixed place, 0x806A1478, holds the talk's page as shown (Shift-JIS, names filled in,
  a tab and 4 bytes a pause, 0x02 and a byte a code, 0x0C a page of the same message); the speaker's name at
  0x806A1460. The prologue's captions come from a timeline of their own (a table at 0x801EF658) and aren't read.
- **In play:** 25 pages of the classroom said (audited 2026-12-12 on 6 of them, by a reader who hadn't seen what was
  said: 4 the same, 2 said whole while the picture still typed; the rest not checked). Then control in the classroom (state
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
- **Second try (record 55 to 63):** from `tos-party`, the last walk's moves replayed end at the hallway's near door on
  the right, back into the classroom; the classroom's pupils talk (three pages and an item's message said; audited
  2026-12-12: the same text, or the picture still typing it). The first saying after the state loads was wrong: a
  tutorial's page, its window gone, said over the empty hallway. The buffer keeps a page after its window closes, so
  the reader needs to know whether a window is up. `walk_to` (3d) with the place at 0x80E56F94 /
  0x80E56F9C stops at once in the classroom ("the stick doesn't move the two numbers"): that place holds in the
  hallway (where `place_find` found it) but not, it seems, in the classroom; and an `a` pressed near a pupil starts
  their talk again, so pushes between presses don't walk.
- **Next:** the school's exit is still unknown. Offline needs the map files read (CAB/LZX: a decompressor), or in
  play: from a state taken in the hallway itself (none yet: `tos-party` is in the classroom), `place_find` there, then
  `explore` with `to` the far end and long pushes (no `a` near pupils). The bar then: the classroom's talk (25), the
  door's and the pupils' (5 or more), and the first place outside.
## Another Code: Futatsu no Kioku (DS)

Parked at 18 of 80 calls (2026-12-12): the text is found, what points at the page shown isn't, in main memory or the DTCM.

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
- **With the DTCM (2026-12-12, record 16 to 18):** DS snaps now keep the ARM9's DTCM (16 KB at 0x0E000000). Four snaps
  from `anc-boat` a press apart (the captain's narration: a page, two between, the next page typing): no word in main
  memory or the DTCM points into either pool of the lines and moves with the page, and no 16- or 32-bit offset grows
  by the pages' distance (one did by chance: a resource table's count). The page isn't anywhere else as text either
  (Shift-JIS, UTF-16, EUC). The DTCM holds the stack: its pointers there are into the heap's pictures.
- **So:** the script's place is likely in the ARM9's ITCM or registers, which no snap holds, or the caption is drawn
  from glyphs no copy of the text is kept for. Reading the drawn glyphs would need the DS's video memory, which no DS
  core gives the harness. Not worth more calls until one of those exists.

## Subarashiki Kono Sekai: It's a Wonderful World (DS, AWLJ)

Parked at 20 of 50 calls (2026-12-12): the font and the codes read, a reader drafted (branch twewy-reader, wip); which bubble is up not found.

- **The way:** power-on; at the title, touch the red emblem on the lower screen (`touch` at about (-0.71, 0.24));
  START does nothing. The opening film, a caption, the title, then `a` on to the crossing: the first speech
  bubbles on the top screen (state `twewy-first-talk`).
- **The text:** Apl_Fuk/mestxt.bin (953 KB) with mestable.bin (its index, found loaded at 0x022A2430): 16-bit codes
  of the game's own (0xFFFF, 0xFFFE ends), no Shift-JIS on the card. The text isn't loaded whole, and no 16-byte
  stretch of it was found in three snaps a page apart: the bubbles' lines may come from each scene's script instead.
- **The font (found offline, 2026-12-12, no calls):** Static/Font_Funakosi.bin is a "pack" whose one entry is the DS's
  LZ10 0x20 bytes in (the stream runs past the size the pack gives); unpacked, another pack of 12 entries: a lookup by
  Shift-JIS lead and trail byte (entries at 0xA0 and 0x5A0), an 8x12 font (0x28A0: 16 bytes, then 12 bytes a glyph,
  a bit a pixel, low bit leftmost; 4640 glyphs, JIS order) and a 16x12 font (0x15640: 24 bytes a glyph, two bytes a
  row, low bit leftmost; JIS order, half-width signs first). Apl_Fuk/Grp_Font.bin holds picture sheets, not the
  dialog font (its streams are LZ10 too, 0x20 into each entry).
- **The codes:** the game's 16-bit codes (mestxt.bin, up to 2283) are a charset of its own: 95 to 177 the hiragana and
  178 to 263 the katakana, in JIS order (found from the letters' frequencies, then in memory); 271 ？ and 272 ！; the
  kanji (264 on, by the codes met) are not in JIS order, so they are labelled from pictures, as Live A Live's were.
  No table of the codes to Shift-JIS or Unicode was found on the card or in the unpacked program and overlays
  (backward LZ).
- **In memory (record 11 to 15, 2026-12-12):** a 16-bit string at 0x02254640 holds a bubble's codes (0xFFFF between
  parts) for some bubbles, not all (a thought bubble's never). Snaps every 6 frames after a press (twd-003-00 to -24)
  show the scene's whole text, every bubble of it (0xFFFF ends a bubble, 0xFFFE breaks a row, 0xFFBC/0xFFBE marks,
  290 ‥/…, 264 、), at about 0x02080D40 for only some 24 frames as a new bubble starts, then gone.
- **A reader drafted (record 15 to 20, branch twewy-reader, not for merging):** it keeps the scene's text when the
  buffer holds it and says the bubble a counter names, with kana by rule and a first table (signs, six kanji read off
  pictures). In play it said real lines, but not the ones up: the counter it uses (0x0206D1DA) steps 1 to 4 a bubble.
- **What was tried for "which bubble is up"** (snaps every 4 to 6 frames over two bubbles' text windows, twd-003-* and
  twf-004-*, and six snaps with a known bubble up): no byte, half-word or word steps with the bubble in all of them;
  no word points into the bubble being drawn while the text is there; a thought bubble's text is never anywhere in
  memory outside that window (not as codes, Shift-JIS, nor any JIS-ordered numbering). A word at 0x0207E904 counts
  the scene script's steps (the bubble up is that less 78 in the later snaps, one off in the earlier, a jump of two
  once): bubbles are among other steps.
- **Next:** the scene's script (which step is which bubble), to turn that step count into a bubble; or say each bubble
  of the scene's text as its window opens, in order from the scene's start (if a window opens once a bubble).

## Eternal Arcadia Legends (GameCube, GEAJ8P)

Parked at 76 of 110 calls (2026-12-12, second time): the reader works on every talk page met (branch `eal-reader`);
the bar's run reached 24 pages over 5 places, and two walks on through the enemy ship from the hall stalled.

- **The way:** power-on, Start twice at the title, `a` on the menu's first item (a new game), `a` on rumble (state `eal-setup`); the setting
  pages, then the opening on the enemy ship's bridge (state `eal-opening`), the lookout, the deck, a fight pressed
  through with `a`, a chest in the hold (state `eal-hold`), the door ahead (`a` opens doors) and the corridor to the
  hall: the commander's talk and a second fight (state `eal-hall`).
- **The page:** field scripts (field/*.sct) are AKLZ-packed (Sega's LZSS: a 16-byte header, size big-endian at +12,
  Okumura LZSS with a 4 KB ring from 0xFEE) and plain Shift-JIS inside: `\h(header)`, `\n`, `\e`/`\c` ending a
  message, one message a page. Running tasks are 16-byte records (table at [0x80305588], count at 0x80305594, last
  word = task+0x80); a script task has 0x004D5F00 at +0x7C and the page's message at +0x88 (a choice's at +0x8C).
  Typing is about 4 frames a character: the stand is 30 frames and 2 a byte.
- **Counts:** from `eal-opening` to the hall, 24 pages, every picture whole, places: the bridge, the lookout, the
  deck, the hold (a chest's message), the hall.
- **The walk (record 35 to 49):** after `eal-hall` the hall is under alarm light; `exits` with `stick` from the wall
  ahead: up-left and right fade into random fights (states `geaj-x1-up-left`, `geaj-x1-right`); right from the
  machine climbs stairs to a shutter that `a` doesn't open, and no way from there leaves within 500 frames.
- **The scripts in order (offline):** each field script names the next by file: me201a (24 pages, the opening),
  me200a (9, the deck), me101b (18, the ship's inside: map a101b with a side piece a101ba04), me101c (29, the
  scene the walk is after), then me028e. The pages already met at the hall are me101b's side piece; still unmet in
  me101b are a crew member's three at a passage and seven after the hall's fight (the commander leaving, a door
  locked behind him, the hero finding it shut), and me101c is loaded at the end of those.
- **Places (offline and in play):** the hero's place is three floats at 0x803029a4 (across, height, along); the
  stick's up raises along, right lowers across (camera as at `eal-hall`). Start (-69, 16, 283). me101b's code holds
  (-32, 16, -104) facing 180 three times (the crew member, it seems) and (-63, 53, 226) with 15 (a spot one floor
  up, over the start). a101b.ect and a101b_ep.enp are the random fights' tables, not events.
- **The walk (record 61 to 76):** straight up from `eal-hall` ends at a wall (state `eal-wall`); `walk_to` (3d) to
  the crew member's place stops at a rail at (-70, 213); `explore` (grid 20, stick) found only a strip across
  -100..-60, along 200..360 before its time ran out (25 places a call). Back, left and up from `eal-wall` reaches
  the foot of the stairs up, where a random fight starts every time; 60 `a` presses don't finish it (it sits on the
  command ring).
- **Next:** the fight's mode address (for `explore`'s and `steps`' `fight`), found from a snap in a fight against
  one on the field; then `explore` from the stairs' foot with `to` the spot one floor up, and `a` at the shutter
  again facing it. The bar then: `eal-opening` to the hall, `state_load` at the new start, recorded as other
  state-based bars.

## Tengai Makyou Zero (Super Famicom): its clock check fails under snes9x

Parked at 17 of 80 calls (2026-12-12). bsnes-mercury (balanced) doesn't load the cartridge at all ("the core couldn't
load"); snes9x does, and boots into the cartridge's own SPC7110 check program, every test OK but RTC TIME NG.

- **The file:** 5,242,880 bytes (5 MB exactly), no copier header; HiROM header at 0xFFC0: map 0x3A, type 0xF9
  (SPC7110 with its RTC), ROM size 0x0D, RAM 0x03; the 16-bit sum of the file (0xDE89) matches the header's
  checksum. The usual No-Intro layout: 1 MB of program ROM, then the 4 MB data ROM. bsnes-mercury's binary has the
  SPC7110 and the Epson RTC compiled in; why it refuses the file wasn't looked into.
- **snes9x's clock (from its source, master):** RETRO_MEMORY_RTC is 20 bytes, all zero after a load (a day 0 of
  month 0): a BCD digit a byte (seconds to year), the weekday, control registers CR0-CR2, a little-endian time_t of
  when it was last brought up to date. The digits move on from the host's clock only when the game writes certain
  registers (the latch turned off, CR0 or CR2), never on a read, and not while CR0's HOLD bit is set.
- **Tried (the harness now keeps save RAM and the clock between loads, and sets an SPC7110 clock to the host's time
  when none is kept):** a clock set to now, at fast pace and at realtime pace; the save RAM and clock the check
  program itself wrote put back on the next load (it sets the clock to 2000-01-01 with HOLD set, 24-hour, and fills
  save RAM with 0xAA, then says "backup broken" again); save RAM zero-filled, so its last 16 bytes aren't the 0x11s
  that TCRF says start the test mode; a reset (a step with `reset`) after the check. Every time: RTC TIME NG.
- **So:** the check wants to see the clock count, and snes9x's clock doesn't count through the check's reads. A
  RetroAchievements set exists for the game (played in RetroArch), so some core gets past it: likely one whose RTC
  ticks with emulated time (bsnes/higan), or another snes9x build. Which core the harness uses follows Genkan's
  emulators: the owner's call.
- **Next:** with a core that gets past the check, the text: the script is in the SPC7110's packed data ROM (no plain
  Shift-JIS in the file), so look for the page in work RAM first.

## Tomodachi Collection Shin Seikatsu (3DS, CTR-P-EC6J)

Parked at 67 of 75 calls (2026-12-12, five times): the reader (branch `tomodachi-reader`, not for merging yet) reads
the talk windows and the Miis' lines, but leaves out the names the player gave; no bar.

- **The core:** `azahar_fcram_libretro.so` (the FCRAM shown at 0x14000000); the plain `azahar_libretro.so` shows only
  VRAM, and the two cores refuse each other's states. States on the FCRAM core: `tdf-island-name` (the opening's
  second page), `tdf-mii-maker` (the Mii maker's second tutorial page), `tdf-profile` (the Mii's profile form,
  empty, the default face kept), `tdf-registered` (just after the Mii is registered: its personality shown) and `tdf-room` (the Mii at room 101, the
  room's tutorial page up).
- **The way:** power-on; the setup prompts are touched, not pressed (`touch` with the stick's place): いいえ at
  (-0.42, 0.85) twice (a demo's data, the DS game), OK at (0, 0.85), then the date's 次へ at (0, 0.86), the time's
  決定 and はい at (0.36, 0.86). The opening's pages take OK at (0, 0.85); the island keeps a default name (the
  console's user name, "AZAHAR"), and its reading is chosen at (0, 0.546). Then the Mii maker: from scratch at
  (0, 0.34), a figure at (-0.3, 0.47), the tutorial's OK at (0, 0.86).
- **The page:** every box of text has its text whole (UTF-16 with LMS tags, ended by a zero) 0x14 past a header: a
  float 0.8, 0x5544, the buffer's size in characters and 4, two heap pointers. Size 0x404: the four talk windows,
  0x3F800 apart from 0x1A0A82C4; 0x204: four boxes for a Mii's line along the bottom, the one seen at 0x1A07DDC8;
  smaller ones are buttons and labels.
- **Up or not:** a box keeps its text once closed and may hold it before it opens. It is up while the byte 0x77 before
  its header (opacity) isn't 0 and bit 0 of the one 0x75 before (flags) is set: right in all 13 snaps held against
  their pictures.
- **Correction:** earlier notes here said every page said in play matched its picture. They didn't: two were said over
  a screen with no window (fixed by the rule above), and the pages with a name in them were said without it. The
  fixed reader has run on snaps only, not in play.
- **Names:** tags in the buffer (group 1, type 0 and 8 a Mii's; group 4, type 11 the island's, type 17 its 島), filled in
  only as drawn: no line with a name in it stands anywhere. The island's name is at 0x19D01000 (absent in the two
  snaps before it is given, there in the rest); the Mii's record has two at 0x19DF1294 and 0x19DF1314, from its
  registering on. Which of the two a tag means can't be told while every name is the console's "AZAHAR": it needs
  a Mii with names that differ.
- **The Mii maker's touch points** (the stick's place over the whole picture, the lower screen the lower half): the
  tutorial's OK (0, 0.86); the editor's lower tabs: back (-0.9, 0.943), face (-0.48, 0.943), profile (-0.26, 0.943),
  register 登録 (0.5, 0.943); the profile's explanation OK (0, 0.86). The profile form's fields, each opening a
  keyboard or a picker: surname (-0.4, 0.285) and name (0.4, 0.285), nickname (-0.4, 0.455), birthday (-0.1, 0.634),
  adult or child (0.55, 0.634); all five are required.
- **Filling the profile (record 33 to 50):** the console's keyboard gives back its default text at once, so a touch
  on surname, name or nickname fills it with "AZAHAR" (the emulator's user name: generic); the year picker opens on
  1990 and its OK is at (0.36, 0.86), which also set adult and the creator; the month/day box (0.075, 0.634) opens
  01/01, OK at (0, 0.86). Then a third tab (voice, (-0.06, 0.943)): its tutorial's OK, then the first preset voice
  (-0.5, 0.285); a fourth (personality, (0.14, 0.943)): its tutorial's OK, the five sliders' middles at x -0.02,
  y 0.13, 0.297, 0.459, 0.626, 0.793; register (0.5, 0.943) and はい (0.36, 0.86).
- **After registering (record 50 to 57):** the result's OK (0, 0.935), two narration pages (OK at (0, 0.86)), the
  island map with the apartment building (入る at (0, 0.935)), then room 101 and its tutorial pages: three places
  so far with pages (the island's narration, the Mii maker, the room).
- **Room 101 (record 57 to 67):** its page's OK (0, 0.86), 入る (0, 0.935), a page in the room (it comes some 900 frames
  later), OK, then the Mii's bubble (-0.39, 0.32): its line along the bottom (state `tdf-mii-talk`), then a page asking
  for a second Mii. One page a step: 3 in 7 calls, so 30 pages want more Miis on the island first.
- **Next:** a second Mii (the maker's touch points above) with names that differ, if the keyboard can be made to give
  them; the names' tags filled in and tested; the fixed reader seen in play; then the bar.

## Mother 2: Gyiyg no Gyakushuu (Super Famicom, SHVC-MB)

- **Where it stands:** 44 of 44 over 4 scenes, stitched from several sessions' talks, 16 of them one question's loop
  come round again: 28 distinct, where a bar wants 30 or more from one run.
- **The kept route (played offline 2026-12-24, 0 counted calls):** the eb-* states (bsnes-mercury balanced,
  3230c966, today's core; all from mb-x7, which has no route of its own) walk from the hill at night (eb-1 to eb-12,
  x 920 to 960, y 25 to 36 at 0x7E46FA/0x7E46FC) down to the house (eb-13 on, x 250 to 315) and back up (eb-58 at
  958, 27). `replay` eb-1 to eb-58 with the script: 745 moves, 30,619 frames in 48 s, 18 sayings, only 2 distinct
  (the answers to a check). The talks the bar counted were played off this route and not saved into it.
- **Loading:** `script_try` needs the catalog's bundled script (scripts/sfc/SHVC-MB.lua) and `data` {tbl: the
  table's text}. No save of the game is in the harness's saves.
- **Next:** a new route from eb-1 through the talks (the hill's people, the house), with `walk_to` on the position
  above and each person's place found offline from the sprites; then one replay of it, 30 distinct pages counted
  with the loop once.
- **The route so far (second offline round, 2026-12-24):** from eb-1 (the bedroom, the menu up): B, `walk_to`
  993,128 then 980,125, up into the door: the hall at 941,111; `walk_to` 920,112, left to 913,112; the stairs as
  eb-5 to eb-6's moves (up 8, left 40, twice). Downstairs (eb-7, 927,27) the table stops a walk right on rows 26 and
  27: round its left end (922,31) and along row 31. A press of A opens the menu, a second picks talk.
- **Why parked again:** the sister wanders (930,30, then 935,29, then 940,29, then below), so a walk to where a
  picture showed her finds nobody; 8 tries said only "nobody there". `things_find` gives no people's list (Ness's
  place is kept only at 0x7E46FA), and `interact` needs one. Next: the people's places in memory (`trend` or
  `changed` while she walks), then `interact` with them.

## Zelda no Densetsu: Twilight Princess (Wii, RZDJ01)

- **Where it stands:** 25 of 25 over 5 scenes from two passes (2026-11-26); a bar wants 30 or more from one run.
- **One run, played offline (2026-12-24, 0 counted calls):** `load` tp-b (saved live, dolphin a73007fb, today's
  core; options nunchuk and one CPU thread), `script_try`, `replay` to tp-end then to tp-x13 (tp-x13's route goes
  on from tp-end's): 23 pages over 3 places (the spring at dusk 15, the house next morning 6, the path 2); then 3
  more, the path's talk said again. The name screen takes the first 89 moves. About 55 frames a second at 8
  processors: 7 calls of 120 s from tp-b to tp-end, so a live chunk of 60 s holds about 3,300 frames.
- **Save:** the game's Wii save folder (title 525a444a, data) is empty and the route writes none.
- **Why parked:** 7 more pages need a new talk (Ordon village, or the spring with Ilia), past a walk in 3D; no live
  place pair is known, and stick pushes judged from pictures move the hero slowly (one 360-frame push, a few steps).
- **Next:** a live place pair (`place_find` over a walk, or the player's actor in memory), then `walk_3d` to the
  village; one replay from tp-b through it, in chunks of 60 s or less.

## Gensou Suikoden (PlayStation, SLPS-00097)

- **The reader works in play (offline, 2026-12-24, 0 counted calls):** from power-on on pcsx_rearmed c655cd42
  (today's core), the build check refuses the script at power-on: wait 1,500 frames, then `script_try` (the
  catalog's bundle and `data` {tbl}), then the rest of gs1-lay-end's route (saved live 2026-12-22), then A every
  150 frames: 32 sayings, 24 whole pages, all distinct, over 3 places (the waiting room, the carpet corridor, the
  throne hall); the talk ends at frame 14,123 and the hero stands in the corridor.
- **More in the corridor:** the maid (left 20, up 50, left 14, up 40, up 10 from where the talk leaves him; two
  pages, a third press starts her again), the guard by the top door (one press of A to close, right 24, up 40, up
  10: two pages), the right guard (close, right 30, up 10: one page). 29 distinct whole pages in all.
- **Why parked:** one page short. The corridor's way out isn't found: at its foot the hero goes behind the wall's
  edge and out of sight, at every offset tried (4 to 140 frames left or right, then down), and no room changes.
- **The hero's place (second round):** the word at 0x8018111C, its low byte x and high byte y (`walk_to` with size
  1 and 0x8018111D). 0x80181B84/88 are the view's scroll, which stops at the room's edge (why the hero leaves the
  picture). The corridor, by `explore` and `exits`: open floor from y 72 down; a band x 2 to 52 at y 86 to 92; the
  foot x 16 to 26 at y 106. No push at either end of the band or along the foot changes the room (400 frames each).
- **Next:** where the way out is (the throne room's door past the guards, or an event), or a talk with someone else
  in the corridor for the 30th page; then the run, with snaps at whole pages.

## Pocket Monsters X (3DS, CTR-P-EKJA)

Added from the branch `pokemon-x` (bd8a9fd), where these notes were written and never merged; the record counts 57 calls.

Short of the bar at 60 of 72 calls (12 kept): the reader works (lib/pokemon3ds.lua and the script on branch
`pokemon-x`), but the opening gives about 16 pages before the game hands the bedroom over to free walking, and
the way down the stairs to the next talk (mom's, then the neighbours') wasn't found.

- **Look first, then press.** The card's first screen asks which language to play in (English first): a run
  that pressed A there played in English (4 calls). Japanese is the list's sixth: `down` five times, A, A
  (begin). The next question (kana or kanji) takes A for kana. The same lesson as Tobidase Doubutsu no
  Mori's keyboard: measure or read the screen from a picture before pressing.
- **Check a new reader on a fresh start's snap before a live run.** The header first used (0x5544, 0x220) is
  every heap block's; the reader took the first one after a fresh start and said nothing for a whole run (4
  calls). Snaps from the run the reader was found in can't show that.
- **Cap the presses near a keyboard.** Paced A presses ran on into the name keyboard and typed into it; a stop
  once the reader has said nothing for a while (a STILL-gated stop) would have saved the steps.
- **The talk window**: UTF-16 in a heap block whose header begins 0x5544, 0x220 and has 0x10C 16 bytes in (every
  heap block has the first two words; a few have the third; the window's is the one that holds a page). Codes:
  0x10, a count, that many words (0x10 0x0001 0xBE01 ends a page); a line feed a row. Found where it was last, or
  by a scan; said once it has stood 150 frames. The game writes a page before it types it.
- **The build**: the card's `.code` is BLZ-compressed. Unpacked, X's and Y's programs load at FCRAM 0x1B7C4000
  and differ at offset 0x8670: a key of 16 characters, 「h0VRqB2YEgq39zvO」 in X, 「Slv7vHlUOfqrKMpz」 in Y. Y's
  script is X's with its key.
- **The name keyboard** is the pad's: A types the key under the cursor, START goes to its done key; six characters
  at most (a seventh A gives a can't-enter message).
- **The bedroom** (zone 5 of a/0/1/2, `yomikata garc --warps`): one warp, to zone 4's warp 1, its numbers
  x 63, height -9, z 279. The player's place: floats at 0x1AAE7EBC (x, height, z; a step is 18), with copies.
  Walked with a snap after each leg (states `px-g` the landing at x 279, z 243; `px-k` the room's lower left):
  from the landing, up stops at z 207 and down at 243; left goes back through the room to x 45 at z 243; down
  from there stops at z 261, and right and down from (45, 261) don't move him (the desk and its chair). No warp
  was crossed. So either the stairs stand past the desk where the warp's numbers say, or the warp's numbers
  aren't the player's units (the landing's x 279 matching the warp's 279 misled once already). **Next**: snaps
  at more of the room's corners against the warp's numbers, or the zone's map (collision) data for the room's
  shape, before more walking. Calls: 51 of 56 (5 kept).
- **Then** (budget raised to 72): every place logged is a tile's centre (9 plus a multiple of 18), and the warp's
  (63, 279) is one; the side route (up, right, down, left from `px-k`) stood him exactly on it (state `px-l`),
  and short pushes down, left, up and right from there (z 297; x 45; no move; x 63) changed no zone. So the warp
  isn't taken by standing or stepping on its tile in the player's own units: either its numbers are another
  grid's, or a warp is taken some other way (its record's other fields: 0x0503, a size 1 by 2). Stopped at 60 of
  72 (12 kept). The opening still wants a run with the fixed reader.
- **States**: `px-b` the professor's opening (Japanese, kana), `px-c` the bedroom after the name, `px-g` the
  landing; `px-h` a fresh start's opening through the keyboard.
- **The core changed (2026-12-24, offline, 0 calls):** the px states were saved on an FCRAM build with sha
  dca4854e; today's `azahar_fcram_libretro.so` is bbd7b90f, and a 3DS state doesn't load across builds. So a run
  starts from power-on. px-c's route from power-on still plays on today's core: the bedroom by frame 31,684, the
  route's end at 41,221. Offline the core runs some 260 frames a second (a steps call stops at about 120 s).
- **The stairs, found:** not at the zone's warp numbers. From waking at (63, 225), walk down to the room's bottom
  edge (z 297), then right along it: the height falls (1, -5.7, -11.6) from x 117 to 177, and the place jumps to
  the floor below (567, 629). Mom's talk starts at once. The earlier runs turned right a row too high.
- **The reader, a second window (branch `pokemon-x`, c0796d0):** mom's window is a heap block of size 0x420 with
  0x119 16 bytes in, not the opening's 0x220 with 0x10C, so nothing was said there. Both pairs are now taken,
  and no other (a test fails on the old reader). Mom says about 3 pages, the last asking about his pyjamas; then
  the boy has control at the foot of the stairs. Unknown: the way on (back up to change, or the front door).
- **Why parked again:** three open questions (the way on after mom, the neighbours outside not reached, whether
  the professor's screens are a place), and the calls: the route to the bedroom is 41k frames, 2 steps calls
  under 90 s each, so a bar run is about 11 to 13 calls (load, script_try, 4 or more steps, 2 saves, sheet,
  snap_lines, compare) against 12 left.
- **Next:** the way out of the house offline from power-on (px-c's route, then the stairs walk above), the pages
  and places counted to the neighbours, and an exact call plan before any ask.

## Layton Kyouju to Kiseki no Kamen (3DS, CTR-P-AKKJ)

Added from the branch `layton-kamen` (193965e), where these notes were written and never merged; the record counts 48 calls.

Short of the bar at 45 of 60 calls, and parked again at 49 (11 kept; see "Resumed" below): the reader reads the talk window (lib/layton3ds.lua, the script
on the branch `layton-kamen`), but after the opening's tutorial talk the game goes on only by touch investigation, and the
next talk wasn't reached.

- **The talk window**: an array of 16-bit Shift-JIS codes at 0x14D62888 (little-endian, the furigana inline and
  unmarked, tags as small numbers, a stray slot before a tag inside a page, no row breaks, no end) and a 16-bit
  count of what has typed at 0x1B32DCFA. The reader finds the page's entry in the scene's script (Shift-JIS markup
  in the heap, `[base/reading]`) by what the array begins with, and says it without the readings. Read offline on
  4 pages, all as their pictures show them. Build check: the English title at 0x1B153270.
- **Touch**: `touch` with the stick's place works on the 3DS (the title, the name keyboard, menus). In search mode
  (the magnifier, lower screen's top right) a slide on the lower screen moves a small cursor on the upper one,
  about 1.35 px a px; the view turns once the cursor nears an edge; the cursor turns orange over a hotspot, and
  the end of every slide is a tap that checks what is under it (scenery gives a comment in a bubble, not in the
  talk window). The lower screen outside search mode is the town's map.
- **What starts what**: each place's compiled script (lt5_a.fa, res/plc/pNNNN.xq; `yomikata l5 --script`) lists
  its objects (`Place_ActObjAfter`: a name, a kind, a position in the street, a radius, and what it starts). For
  the opening's street, p1010:

| Object | Position (x, y, z) | Starts |
|---|---|---|
| person: the ringmaster's assistant (the script's first such object) | 35.6, -13.1, -236.6 | the zoom tutorial, part one (events 01_010200-010230, talk window) |
| the move tutorial's area | 93.4, 183.0, -636.6 | the move tutorial |
| the tutorial's hint coin | -92.3, -30.0, -689.1 | the hint coins' tutorial |
| zoom point one | -72.6, -38.7, -489.0 | a zoom toward the south street |
| person: the first policeman | -56.1, -13.4, -289.8 | two talks of his (the hoofprints; a later day's) |
| person: the second policeman | -122.4, -15.3, -595.3 | the riding minigame, at night only |
| four more people by the fountain | about 28-41, -13, -232 to -254 | later days' and nights' talks |
| Tobj1-6 (scenery) | e.g. the neon -134, -13.6, -350.6; the fountain 14, -15.4, -284.1 | check comments 10-60 |
| coin1-3 | the left building's top, above the fountain, the right blue roof | hint coins 1-3 |

- **Next**: aim at the ringmaster's assistant. Either project his position through the camera (no 4x4 in the snaps fitted two objects
  to their pictures: the view and projection may be kept apart), or sweep only the people's height right of the
  fountain in small steps from state `lk-h`. 20 taps there (`lk-i`) glowed at 8 places and said no talk.
- **States**: `lk-d` the street before the tutorial's last pages, `lk-e` the street in normal mode, `lk-f` search
  mode, `lk-h` search mode with the fountain centred, `lk-i` after the 20 taps, `lk-j` after the aimed sweep below.
- **Resumed (calls 46-49), one aimed session from `lk-f`.** The cursor is a pair of floats (x, y, in upper-screen
  pixels) at 0x1B32F6E0, copied in several places nearby. A slide of 100 px moved it from (20, 219) to (170, 219),
  read from the snaps `lkh-0` and `lkh-1`: 1.5 px a px. The 1.35 above was read off pictures while the view turned.
  (20, 219) looks like the corner the cursor is held to. Twenty slides of 15-25 px (snaps `lkm-*`) took the cursor
  over the man with the balloons right of the fountain, and it turned orange over him at several slide ends.
  No talk came: only one slide end in twenty gave a check (a scenery comment in a bubble). So a slide's end is not
  a reliable tap. The person objects' heights (y about -13) put the assistant at the people's height by the
  fountain, below the balloons, not on the balloon man.
- **The tool that would unblock this** (held back by the rule of two until a second game needs to aim by an
  address): aim by the cursor's address rather than by picture. Slide until the floats at
  0x1B32F6E0 lie within a box (a `steps` `until` that takes a range, where today it takes one value), then a
  separate short tap with no slide. Aim first at the people's height in front of the fountain, from `lk-f`.

## Twilight Syndrome: Tansaku-hen (PlayStation, SLPS-00102)

- **The reader works in play (offline, 2026-12-24, 0 counted calls):** pcsx_rearmed c655cd42 (today's core); the
  build check refuses the script at power-on, so wait 1,500 frames, `script_try` (the catalog's bundle and `data`:
  ch0 to ch4, chx, codes, tbl), then the rest of tsy1-lay-end's route (saved live 2026-12-22), then A every 150
  frames: the opening's rumours over pictures of four places, the girls in a dark room, a classroom and the
  corridor, 25 sayings to frame 15,087; walking right to the barred stairs adds 3. 28 sayings, about 27 screens
  (two sayings are one screen's two rows), over 3 places or more.
- **Why parked:** a few pages short; the way on (the other stairs "at the far end") isn't found. Left 4,000 frames
  then up changes the scene (the bar at the top, a dot on the corridor, jumps to the other end); a second floor's
  length with up and A every 200 frames says nothing; no button examines. `exits` misses this game's cuts (dark,
  no fade): it said no change where up had changed the scene.
- **Next:** the floor and the place along the corridor in memory (`trend` while walking, `grouped` over floors),
  then the way to the third floor's toilet, where the talk goes on.

## Layton Kyouju vs Gyakuten Saiban (3DS, CTR-P-AVSJ)

From the same branch; the record counts 12 calls.

Parked at 13 of 40 calls (27 kept), before any text: after the title's new-game item the screen goes
black and stays black (15,000 frames watched, A and touch pressed). The core runs fast through it (9,000 frames
in 34 s): the game waits on something. With the core's log (`load` with `log: "warn"`, status(core)) the core
says only what it says at any 3DS game's start (stubbed services, no network, no BOSS database, no ClCertA file),
nothing while it waits, and names no missing system file. Next, offline: what the game's code calls on a new
game (its opening film: Mobiclip, the MVD service?); that would be the core's to fix, and worth reporting to
Azahar. States: `lv-a` the title, `lv-b` the black screen.

## Layton Kyouju to Choubunmei A no Isan (3DS)

Stopped at 29 calls by the record (2026-11-28 and -29, 12 runs), before any text: after new game the screen goes
black and silent, as in Layton Kyouju vs Gyakuten Saiban. Ruled out then: the environment, the pace and the extra
data; the GL context was suspected. Remus's lead (2026-11-29, from Genkan on the Thor): both Laytons get from new
game to their name screen within 10 s in the standalone Azahar app, so the stall is the libretro core's path
(azahar_fcram in the harness), not the games'. States: `al-b`, `al-c` (the boot before the stall).
**Next**, offline first: the core's options (HLE services, async shaders, CPU clock) against the app's defaults.
These notes were in a handoff only until 2026-12-24.

## Shadow Hearts (PS2, SLPS-25041)

Parked at 452 calls by the record (2026-11-25 and -26, 59 runs; a budget overrun against about 150), with no
compare. Field talk is found; the fights' current line isn't. These notes were in a handoff only until 2026-12-24.

- **Field messages**: built on the heap: a run of `%t0%p1`, the speaker's name, 0, the line, 0, … (seen at
  0x00E00AC0); the word at 0x00E00990 points into the one shown (heap too). A draft script read 3 lines right; it
  was never committed.
- **Fight messages**: a copy of the scene's script at 0x00BDD940 (names as marks, %N0 the hero); nothing found that
  says which line is up. The scene's script itself is near 0x01693D80.
- **Fights**: random ones are won by mashing circle (hold 4, wait 26, 25 times). The timing ring's hand is a float in
  degrees on the heap (0x012AFB24 in the first fight, 0x00E6B4F4 in the boss's): `steady` finds it each fight; for the
  first weapon press at 80, 205 and 310 (`press_at`). `place_find`, `press_at` and `steady` were built for this game.
- **Walking**: the hero's place is floats at 0x00AB5F30 (x) and 0x00AB5F34 (z); he turns before walking (explore
  with step 24, grid 16). Holding down for 200 frames walks through the train's carriages.
- **States**: `shh-0` (the card notice: circle), `shh-2` (after new game), `shh-4` (the first carriage, in play),
  `shh-9` (the special carriage), `shh-11` (the first talk window up), `shh-12` (the roof, the first line),
  `shh-b0` (the boss's menu), `shh-b1`, `shh-a0` (a window after the fight), `shh-b2` (the world map).
- **Presses only, checked offline (2026-12-24, no counted calls)**: from \`shh-12\` three pages on the roof, then the
  boss's fight on the ring; from \`shh-a0\` four pages on the roof, the ending film and the title, two windows on the
  world map (its yes or no answered with circle), then a scene in a forest at night of about 17 pages, after which
  the hero walks. About 23 screens with no fight or walk between them: short of the bar's 30.
- **Next**: the fights' current line (then the boss's talk counts), or walking past the forest; not presses alone.

## Tools to build when needed

- **A proportional-font reader from video memory.** For a game that draws its text a character at a time into
  fresh tiles, in a font of varying width, and keeps no page in memory: read the window's pixel rows from video
  memory (lib/gbtiles.lua gives a Game Boy's tiles), cut the glyphs at blank columns, fingerprint each, and look
  them up in a dictionary (the `.glyphs` way, from whole tiles to cut glyphs), saying each unknown glyph with
  its picture so the dictionary is quick to build. Kaeru no Tame ni Kane wa Naru draws so, but keeps its page
  unpacked in work RAM, so it didn't need one. Build it as its own pull request, with synthetic tests, when a
  game does.

## Metal Gear Solid's layout (PlayStation, SLPM-86111)

- **Begun offline (2026-12-22), no calls:** read from the states mgs-b0, mgs-f1 and mgs-f2 (a caption up in each,
  `LINE` set) and the game's code in their RAM. No state has the radio up.
- **What's known:** a caption is one 256×19 sprite at (x, 195) with outline copies one dot off, blitted from a
  texture the game renders the line into (VRAM x 960 in words, y 256, four bits a pixel). The caption's record
  is at 0x800BE438: byte +0 is 1 while one is up, then x and y (halfwords), the sprite's 256 and 19. The text
  window's record is at 0x800BE444: byte +2 a spacing, +3 the gap between rows (a row is that plus 12), +6 flags,
  +7 the width the renderer drew. x = (320 − that width) / 2 (code at 0x8004A240; the set-up at 0x8004A3A0 keeps
  the text's address at 0x800BE470). The ink sits in rows 6 to 16 of the 19, readings above. On the three
  captions every kana and kanji steps 12 and the centring comes out right (widths 192, 180 and 156).
- **The renderer (0x80046AD8, a measuring pass then a drawing one):** ASCII codes (up to 0x80FF) are proportional,
  their widths from 0x8004622C; kanji and kana step 12. The measuring pass treats 0x8021 and 0x803F, 0x8028-0x8029,
  0x9009-0x900E and 0x9015 apart (adding 0, 2 or 8); codes with 0x4000 (narrow) have pairing rules (0x9002, 0x9003,
  0x9004, 0x807D, 0x8123). Lines wrap by themselves at a width limit; rows step by the record's gap.
- **Next:** the width table, the wrap limit and where readings go, read from the code; the radio's window
  (`RADIO` 0x800AC3EC) found the same way; then states with narrow characters, readings, several rows and the
  radio to check against, and a gathering run for them (about 100 calls, a budget ask).

## Policenauts' layout (PlayStation, SLPS-00215)

- **Begun offline (2026-12-22), no calls:** read from the state pn-r1 and the game's code in its RAM. A command's
  page opens with circle; cross backs out.
- **What's known:** a page is drawn whole, not typed. It is one 216×60 sprite at (78, 162), blitted from a
  texture the CPU renders; the speaker's name is a second sprite (40×15 at 28, 168) and the wait mark a third
  (292, 212). No list of the characters' places is kept in RAM, and a PS1 script has no video memory. On the
  page, kana and kanji step 12 from x 78; main rows are about 20 apart (y 168, 188, 208), with readings above
  each. Rows wrap by themselves: the message holds no line breaks. A row holds 17 full-width characters, and a
  character that may not start a row (small kana, 、) hangs on as an 18th.
- **The renderer (0x80057E0C, object, x, y, string, …):** the pen x is in s5 and y in s6. A row is the object's
  byte +0x2F plus 12 (20); a kana or kanji steps the byte +0x2E plus 12. ASCII codes (up to 0x80FF) are
  proportional, their widths returned by the glyph's draw call, with 4 more after 0x8021 or 0x803F unless another
  follows. The wrap limit is the object's word +0x38 (bits 10 to 19), less 12 unless byte +0x32 has flag 2; the
  next character's width comes from 0x80057818. Codes with 0x2000 or 0x4000 have pairing rules (0x9002, 0x9003,
  0x9004, 0x807D), and '#' (0x8023) groups take readings (0x80057880, 0x80057BCC). One line under the picture is
  centred by 0x800562CC (its width from 0x80058D60, at most 216).
- **Shared with Metal Gear Solid:** the same codes, flags and 12 step as MGS's renderer (above). One Lua port of
  this renderer might serve both games.
- **Next:** port the pen, wrap and reading rules for the message copy's codes; check them against pages with
  ASCII, readings, several rows and hanging characters; then a gathering run (a budget ask).

## Xenogears' layout (PlayStation, SLPS-01160)

- **Begun offline (2026-12-22), no calls:** read from a replay of the route between the states xg2-talk1 and
  xg2-talk2 (three talk pages), with memory kept at each.
- **What's known:** the field window's record (0x800C1B84) has the window's x, y, width and height as half words
  at +4 (52, 148, 252, 63 on these pages) and a 14 after them, likely the row step. Its words at +0x28 and +0x2C
  point at two lists of sprites (one per frame buffer), one 13-high sprite per row of text (at x 52, y 148, 162,
  …). The text is drawn into a texture, and each row's sprite grows wider as the row types (12 characters gave
  144). The border pieces and the wait mark are sprites in the record too (from +0x1D8).
- **Why it isn't a grid:** on the pictures the ink of a row starts about 10 below its sprite's y and, with a
  portrait, about 13 right of the window's x; characters step 10 to 14 apart (proportional), and the window
  moves between scenes (one page had its text from x 100).
- **Next:** find the renderer that draws a character into the texture (its pen x and the width it steps), as
  for Policenauts; then lay out each row from the row's sprite and those widths.

## Final Fantasy IX's layout (PlayStation, SLPS-02000)

- **Begun offline (2026-12-22), no calls:** read from a replay of the route from the state ff9-c (five sayings),
  with memory kept at each.
- **What's known:** kana are drawn as one 0x64 sprite each (20-byte packets, two lists, one per frame buffer: at
  0x8009BA38 and 0x80098A24 on these pages), 13 high and as wide as the glyph (4 to 10), at the pen's x; the
  sprite's x is where the glyph's ink starts on the picture, and the picture is 8 lower than the sprite's y.
- **What's missing:** the kanji on the same row (codes 0xFA/0xFB, and the place's own font from 0xFC) aren't in
  those lists, nor in any other 0x64 to 0x67 sprite near them, so where they are drawn from wasn't found. The
  windows' records (0x8007AE84, 0x2C each) weren't read for their place.
- **Next:** find how a kanji is drawn (its primitive and list) and the window record's x and y; then lay out a
  message from its sprites in order, kana and kanji together.

## Tales of Eternia's layout (PlayStation, SLPS-03050)

- **Begun offline (2026-12-22), no calls:** read from the state toe-bar-collapse with presses every 200 frames
  (four sayings), with memory and video memory kept at each.
- **What's known:** the window's record is at 0x800D3664, half words: the text's x and y (48, 32), the widest
  row's width and the rows' height (171, 42), the text texture's place in video memory (896, 268), then 12 (a
  row's height in the texture) and 14 (the row step on the picture); the typing pointer, the name and the state
  follow (the script's TYPED, NAME, STATE). The game draws the whole page into that texture at once, then shows
  each row as one 12-high 0x65 sprite (two lists, one per frame buffer, near 0x801E9E90 and 0x801F1E90) at
  x, y + 1 + 14 × row, as wide as the typing has got in that row.
- **Why it isn't a grid:** the characters in the texture are proportional (a kana steps 9 to 13, a comma about 6),
  their widths seemingly taken from the glyphs' ink with a pixel between, by the CPU; no table of widths was found
  for the kana measured.
- **Also seen (issue #548):** the picture still lags the typing when the script says a line (TYPED at the line's
  end, the last row's sprite three characters short), so a said line's picture can be short of its end.
- **Next:** find the renderer that draws a character into the texture (its pen and width), as for Xenogears;
  or follow the last row's sprite width as it types, a character a step, to get each character's x.

## Boku no Natsuyasumi 2: Umi no Bouken-hen (PlayStation 2, SCPS-15026)

- **What works (2026-12-22, offline, harness image):** games/ps2/SCPS-15026.lua on the branch bn2-reader reads the text
  panel's page: the message at the word at 0x27BBC0, from the code the word at 0x27BBC8 gives (0 for a first page), said
  while the word at 0x27DA90 is 3 and the panel's opacity at 0x2615D4 is 0x80, after the page has stood 3 frames (the
  picture trails the words by 2 or 3). Codes are 16-bit little-endian: 0x8001 a new line, 0x8002 a page end (a time word
  follows), 0x8000 the end. From power-on (memory-card warning left then `a`, title, new game, the name card, then films
  to frame 30,000) two places play with no presses: the harbour (14 pages) and the boy's room (15). All 29 said with the
  right page in the picture, offline. States bn2-f30000, bn2-f34400, bn2-free (route.json beside).
- **What blocks it:** (1) the table: kana and marks are the first game's codes (0x0000-0x0116), the kanji are in an
  order of this game's own, and only the 60 on those 29 pages are in it; the rest read as U+FFFD. The font is
  bk_font.tms (and .lzs) in BOKU2.IMG: a directory of 2,843 entries of 32 bytes sits in memory near 0x6FC7C0 (four
  halfwords, then the name), but its first halfword isn't the file's sector in BOKU2.IMG (the image starts with
  TIM2 pictures every 353 sectors, and those places hold other data), and no glyphs were found in EE memory by a
  scan for 4- or 8-bit glyph blocks. (2) No third place: in the room after its scene the boy turns on the pad but
  never walks, with the stick or the pad, with `pcsx2_analog_mode1` enabled (given, per `status` core) or not, L3
  pressed, 150-400 frames each way; `exits` (8 ways, stick and pad) found no change, and `place_find` found only
  stack noise. Circle gives a look-at line in the same room; Start opens the map.
- **Next:** how the game moves the boy (read the pad handler, or a later save from a memory card), and the font
  read out of BOKU2.IMG once the directory's numbers are understood; then the table whole and a third place.
