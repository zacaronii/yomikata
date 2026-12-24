# Scripts (draft)

**Status: a draft.** The reader runtime in `runtime/` runs this, and `yomikata run` runs a script over snapshots
with it; the first script is `games/gc/G8MJ01.lua`. Scripts have taken the place of the entries' `layouts`
(docs/format.md, "Layouts"); the entries' other fields stay as they are.

A **script** is one Lua 5.4 file for one release of a game. A reader app runs it beside the game: the script reads
the game's memory once a frame and says what text is on screen, who says it, which answers a choice offers and,
where it can tell, where each character is drawn. It replaces an entry's `layouts`: a layout describes where text
is, a script works it out, and working it out is what games with pages, typing, compressed scripts and their own
codes need.

Two rules shape everything below:

- **Stock emulators only.** A script reads memory the emulator already gives out: a libretro core's memory map,
  PPSSPP's debugger, Azahar's RPC. It never stops the game at an instruction, so there are no hooks.
- **Read-only.** A script never changes the game's memory.

## Furoshiki's API, and what differs

The API is the memory-only part of [Furoshiki](https://github.com/sommepo/furoshiki-scripts)'s script API
(`docs/script-api.md` there), with a few additions. The names, arguments and results below are meant to be the
same, so that a Furoshiki script that says `-- reader: no hooks` runs here unchanged, and a script written here runs
there once the additions are filled in (see "Running on Furoshiki").

| | Here |
|---|---|
| `reader.hook` | Not there: calling it is an error, as in a Furoshiki script that says `no hooks` |
| `mem.w8`, `mem.w16`, `mem.w32`, `mem.w64` | Always an error |
| `reader.action`, `reader.progress` | Accepted, so such a script loads, but never offered to the player and never run |
| Big-endian reads (`mem.u32be`, …) | **Added**, for GameCube and Wii |
| `mem.region(name)` | **Added**: video memory and other memory outside the address space |
| `-- reader: build`, `-- reader: needs` | **Added** header lines |
| How often `reader.on_frame` runs | A host may skip frames (see "Frames") |
| Limits | A host sets its own, not below the floor in "Limits" |

## A script

```lua
-- reader: title 架空の物語 (A Made-up Story)
-- reader: reads the message window and the speaker's name
-- reader: version 1.00
-- reader: build 0F1E2D3C4B5A69788796A5B4C3D2E1F001234567
-- reader: no hooks
-- reader: no layout the window's place isn't found yet

-- Made-up addresses, for the shape of a script. The message is a Shift-JIS string the game allocates;
-- a big-endian word points at it, and a byte beside that word is nonzero while the window is open.

local WINDOW_OPEN = 0x80123400
local MESSAGE_PTR = 0x80123404
local SPEAKER     = 0x80123410

if mem.u32be(0x80003100) ~= 0x7C0802A6 then
    error("this script is for another build of the game", 0)
end

reader.on_state_loaded(function() reader.forget() end)

reader.on_frame(function()
    if mem.u8(WINDOW_OPEN) ~= 1 then
        reader.forget("message")
        return
    end
    local at = mem.u32be(MESSAGE_PTR)
    if not at or at == 0 then return end
    local bytes = mem.cstr(at, 1024)
    if reader.changed("message", bytes) then
        reader.emit{
            text = text.sjis(bytes),
            speaker = text.sjis(mem.cstr(SPEAKER, 32)),
            id = text.hash(bytes),
        }
    end
end)
```

## Files

- The source is `games/<platform>/<id>.lua`, with the id of `docs/format.md` ("Identity"). The ids are Furoshiki's
  for PS1, PS2 and PSP. *Open: Furoshiki names 3DS scripts by title id, this catalog by product code.*
- Data a script needs goes beside it as `<id>.<name>`: a character table as `<id>.tbl` (Thingy, `docs/format.md`) or
  `<id>.charset` (Furoshiki's: a decimal glyph number, a tab and the character on each line, `#` for comments).
  `reader.data("tbl")` hands the file over as a string; the script reads it. Codes and characters only, as ever.
  A game that brings its kanji as pictures has a dictionary of them as `<id>.glyphs`: a line for each picture,
  `text.hash` of its bytes in capitals, `=`, and the character it is. `lib/glyphs.lua` reads it, and logs a
  picture it hasn't got (once, as `glyph <hash> <width>x<height>x<bits> <hex>`) and the row of text it stood in
  (`glyph-line <hash> …`): what `yomikata unread` draws for reading (docs/harness.md, "A game's own font"). A
  host may show such a line to a player who wants to report it, or drop it. Pictures drawn where the glyphs go
  that aren't text (a menu's cursor, a prompt's arrow) are named on a comment line of their own,
  `# not text: <hash> <hash> …`, and `dictionary:text(picture)` is false for them: a script leaves them out of a
  page, and a page of nothing else is none.
  A game that keeps only its window's pixels is read with `lib/cells.lua`, which cuts the window's tiles into
  cells (a fixed grid, or a proportional font's glyphs one after another) and asks the same dictionary.
- A script may `require` a module from `lib/` (walking tags, tiles, reading a `.tbl`). What is run and published
  is one file per game with its modules put in (`yomikata bundle`, which `yomikata run` does by itself), header
  lines still first, so a host never loads anything but the script and its data.
- **What a host fetches** is never the source: it is `scripts/<platform>/<id>.lua`, the script with its modules
  in it, which `yomikata index` writes beside `index.json` (CI fails when either is out of date; nobody edits
  them by hand). `index.json` lists each under `scripts`, by game id:

  ```json
  "scripts": {"GXXJ01": {"path": "scripts/gc/GXXJ01.lua", "sha256": "…", "platform": "gc", "runtime": 1,
                         "title": "…", "reads": "…", "builds": ["GXXJ01-00"], "needs": [],
                         "data": {"tbl": {"path": "games/gc/GXXJ01.tbl", "sha256": "…"}}}}
  ```

  A set of discs has one script, under its first disc's id. The other discs the entry names (`aliases`) are listed
  with it too, as `alias_of` that id, where the entry's `versions` give them the same boot program, or where the
  script has a `build` line for the disc's own program. A disc with another program and no such line isn't: the
  script may not fit it.

  The key is the release's id, as for `entries` and as in the file's name. A host fetches the index, takes the
  script for the running game's id when its `runtime` is no more than the host's runtime gives and one of its
  `builds` is the game's (or when it can't tell the build: the script's own check decides then), and fetches the script and each of
  its `data` files again only when their `sha256` changes. `needs` are the regions the script can't do without.
- **No game data,** as everywhere in this repository: addresses, codes, tables and logic are fine; script text,
  glyph pictures and dumps are not. A name plate drawn as a picture may have its names listed by number.

## Header lines

Comment lines at the very top, before any code. A host reads them without running the script.

| Line | | |
|---|---|---|
| `-- reader: title <name>` | required | The title as on the title screen, then the English or romanised name in brackets |
| `-- reader: reads <what>` | required | In one line, what the script reads; what it doesn't goes in the comment below the header |
| `-- reader: version <release>` | required | The release or disc version it was written for |
| `-- reader: build <id>` | required, **added** | A build it was checked on: by its platform's form ("The build", below). One line per build; `validate` refuses a form no host gives. The index is made from these |
| `-- reader: no hooks` | required | Every script here is memory-only |
| `-- reader: no layout <why>` | when so | The script can't say where its text is drawn, and why |
| `-- reader: needs <name> …` | when so, **added** | Regions the script can't work without (`vram`). A host that lacks one doesn't load the script, and says so |
| `-- reader: runtime <n>` | when above 1, **added** | The level of the reader runtime the script needs (below). 1 without the line |
| `-- reader: api <n>` | | Furoshiki's: 2 with `reader.progress`, 3 with `reader.action` |
| `-- reader: touch …`, `buttons …`, `audio …` | | Furoshiki's hints to its apps. Kept; a host may ignore them |

A host ignores a header line it doesn't know. *Open: whether Furoshiki's `tools/check.py` accepts `build` and
`needs`.*

## The runtime's level

What this page describes is level 2. When scripts are given something an older runtime hasn't got (a function,
a region, a channel a script relies on), the level goes up by one, this page says from which level the thing is
there, and a script that uses it says `-- reader: runtime <n>`. A runtime refuses a script that needs more than
it gives, with a message saying so; the index repeats each script's level as `runtime`, so a host with an older
runtime leaves the script alone without fetching it, and falls back as if there were none. The level is the
runtime's `YK_SCRIPT_LEVEL`, and has nothing to do with the version of its C interface (`YK_ABI`), which a host
is compiled against.

Level 2 added the number that `reader.emit` returns and a layout's `earlier`. A runtime of level 1 passes over
`earlier`, so a script that only adds it needs no line for it.

## Dump: a script's reading of everything in memory

A script may define one global function, `dump`, which emits not what is on screen but everything of its game's
text that lies in memory at that moment: a place's whole block of messages, each with `reader.emit` (channel
`interface`, and `meta` saying which it is). A host never calls it. `yomikata run --dump` does, over a
snapshot, so that a place's text can be read through with the decoder and the tables that ship: it counts the
characters that have no reading (U+FFFD), and with `--containing` prints the shortest texts that hold given
characters, which is how a doubtful reading of a glyph is settled (docs/harness.md, "A game's own font"). A
script without the function is none the worse.

## Events: where a scene still waits

A script may also define a global function `events`, which gives the places in the room the game is in now where
an event still waits: a list of `{ x, y }`, in the same numbers as the party's place the harness walks by. For a
game that keeps each room's event places (a table in the cartridge, say) and a flag for each that is done, it is
the room's places whose flag is still clear. A host never calls it; the harness does (`events`, and
`expedition` with `events`), to walk to a scene instead of searching every tile for it. A script without the
function is none the worse.

## The build

Addresses belong to one build of one game. A script is tied to its build twice:

1. The `build` lines, so a host that can hash the game's file picks the right script before it runs anything.
2. **A check in memory when the script loads**, which every script must have, because a host that only sees
   memory can't hash anything: compare a few words of the game's code, or the id and version the console keeps
   (a GameCube game's are at `0x80000000` and `0x80000007`), and call `error(…, 0)` when they differ.

A host compares its own id of the build with the `build` lines whole, and leaves the script alone when none is the
same, so a line in another form is a script that never runs:

| Platform | A build | |
|---|---|---|
| `ps1`, `psp` | the SHA-1 of the boot program (PSP: `EBOOT.BIN`), 40 lowercase hex digits | `exe_sha1` in the entry's `versions`; the game's id only while that isn't known |
| `ps2` | `<serial>-<crc>` | below |
| `gc`, `wii`, `n64`, `fds` | `<id>-<version>`, two uppercase hex digits | |
| `saturn`, `dc` | `<id>-<version>`, as `V1.002` | |
| `md` | `<id>-<revision>` | |
| the others | the header's CRC-32, 8 lowercase hex digits | `header_crc32` in the entry's `versions` |

`yomikata identify` gives them, and `validate` refuses another form, or a hash the entry's `versions` don't have.

**GameCube:** a build is the disc's id and its version as two hex digits, `G8MJ01-00`. The console keeps both
at the start of memory (the id's six characters at `0x80000000`, the version's byte at `0x80000007`), so a host
that only sees memory knows the build, the script's own check reads the same two, and the inbox stores them
with each snapshot.

**PlayStation 2:** a build is the game's serial, a dash, and its CRC as eight lowercase hex digits:
`SLPM-12345-1a2b3c4d`. These are the two things a PS2 emulator says of the game it runs (over PINE, the serial
is the game's id and the CRC its UUID), so a host knows the build without reading the disc: on a device the
disc is often one compressed image, and hashing its boot program there isn't practical. The script's own
check in memory is as on any console. `yomikata identify`, and the harness's `identify`, work both out of a
disc image and give the line whole as `build`: the CRC is the boot program's 32-bit words, low byte first,
XORed together.

**The check needs the game's program in memory,** which it isn't in a console's first moments (a PS1 loads it
after its BIOS has run). A host that loads a script as the game starts must expect "another build" then, and
try again: once a second through the game's first minute, and after a savestate was loaded. Only a script that
still refuses after that is not this game's.

A game that runs one program for its title and another for the game itself has no code that is there
throughout. Its script checks something that is: words of a table the game keeps in memory from power-on. Such
a script loads at the title and reads nothing until the game's own program is running.

`reader.build_id` is the host's own hash of the build, or nil. Furoshiki's is "a hash of the program as it
ships"; *open: which hash, and whether it equals this catalog's `exe_sha1` on any console.* Until that is known a
script shouldn't compare it to a constant.

## Frames

A host calls the script's `on_frame` functions between two frames of the game, never during one, so every read in
one call sees the same moment. Furoshiki calls once for every frame. A host here may call less often (an
emulator reached over a socket can't answer sixty times a second), so:

- the argument and `reader.frame()` count the game's frames, and may jump;
- a script must not rely on seeing every frame. A state that lasts one frame may be missed; follow state the game
  keeps (a page number, a pointer, a count of typed characters), not the moment it changes.

## `reader`

| | |
|---|---|
| `reader.on_frame(function(frame) … end)` | Run the function on each tick, in the order registered |
| `reader.on_state_loaded(function() … end)` | Run it after a savestate was loaded. Every layout is closed first; the script forgets what it knew about the screen |
| `reader.frame()` | Frames since the game started |
| `reader.game_id`, `reader.title_id` | The running game's id, as in the file's name |
| `reader.build_id` | See "The build" |
| `reader.base` | Where the main program was loaded on a console that loads it at a place of its own (PSP); nil elsewhere |
| `reader.picture()` | Width and height of the game's picture in pixels; nothing before one was shown |
| `reader.emit{…}` | Text is on screen (below) |
| `reader.layout(window, {…})` | Where that text is drawn (below) |
| `reader.cursor(index [, "horizontal"])` | Which answer of the choice the game's cursor is on, from 0; -1 on none yet (a number no choice has, under -1 or over 63, is taken as that, with one warning); `reader.cursor(nil)` when there is no choice |
| `reader.changed(slot, value)` | True when `value` differs from the last one passed for `slot`, and remembers it. The first value is a change unless it is nil |
| `reader.forget(slot)`, `reader.forget()` | Forget one slot's value, or all |
| `reader.builder()` | Builds a text with furigana: `b:add(s)`, `b:add_ruby(base, reading)`, then `b:text()` and `b:ruby()` for `emit` |
| `reader.data(name)` | The file `<id>.<name>` as a string, or nil |
| `reader.log(…)`, `reader.warn(…)` | To the host's log. `print` is `reader.log`. In the harness a call's events carry them: every warning, and the first 50 `reader.log` lines of a call (so that a script logging each frame doesn't crowd out what it says) |
| `reader.action(label, f)`, `reader.progress{…}` | Accepted and left alone (read-only) |

### `reader.emit`

Emit a text **when the game shows it, once**. Not before the player sees it, and not again while it stays up:
hosts count what was read. A text that types out is emitted when it starts, whole, if the game holds it whole.

| Field | |
|---|---|
| `text` | Required. UTF-8, lines separated by `\n`, without furigana readings and without the game's codes. An empty text emits nothing |
| `speaker` | The name the game shows, if any |
| `channel` | `"dialogue"` (default); `"choice"`: a choice's answers, one per line; `"interface"`: text of the game's menus and screens, not of its story (below) |
| `id` | What this text is in the game, the same every time it is shown: best a hash of its bytes (`text.hash`). The same id again means the player is rereading. Default: a hash of channel, speaker and text |
| `ruby` | The game's own furigana: `{ {start, length, reading}, … }`, counted in code points of `text` from 0. `reader.builder()` keeps the counts right |
| `window` | A name or number for what the text is shown in. Needed for `reader.layout`; a later text in the same window takes this one's place |
| `meta` | A flat table of strings, numbers and booleans, kept with the event and not shown |

It returns the text's number, the `seq` a host gets with it (from level 2 on; nil when nothing was emitted): what
names the text in a layout's `earlier`.

### The `interface` channel

**Added.** A game shows text that isn't its story: menu labels, the names of items and skills, their
descriptions, a status screen. A script may emit it with `channel = "interface"`, so that a player can look a
word of it up, and it is kept apart from what is read:

- It is emitted like any text: once when it is shown, with the same `id` when it is shown again.
- Give it a `window` and a `reader.layout` wherever the script can: pointing at it on the picture is the only way
  it is looked up.
- **A host must keep it out of the reader, the backlog and the reading counts.** It may offer it only as
  something to look up on the picture, and only while it is shown.
- It is gone when its layout is closed or its window shows something else.

A script may leave interface text out altogether: a host has OCR for menus otherwise. A host that doesn't
know the channel must drop it, not show it as dialogue. *Open: Furoshiki has no such channel; there a script
that emits one would have it shown as a line of its own channel.*

### Menus and pages

A menu is told from a page by what the game does, not by what the text says. Ways a script tells them, the
surest first:

- **The game's own mode.** A byte or word that names the screen (field, menu, talk, fight): find it as a fight's
  mode is found, a snap with the menu open against snaps of talk (`grouped`, or `changed` with `differs`), and
  read it before anything else. Chrono Cross's field data (0x80037E52: 1 on the field, 0 while a fight's code
  lies over it) is of this kind.
- **Where it is drawn.** A menu's windows are often another layer, another plane, another set of sprites or
  another palette than the talk window: Golden Sun's menus are on the background while its talk is in sprites,
  so its reader never sees their text, only their cursor, a sprite of the same shape, which its dictionary
  names as `not text` (above).
- **What the window is.** A talk window is opened by the script's text; a menu's is set up by the game's menu
  code: a window's record often says which (a type, a flag, the routine that drew it).

What is then done with a menu's text is the `interface` channel's (above): emitted once when the menu shows it,
with a `window` and a `reader.layout` for each pane, never as dialogue. A menu of the kind Final Fantasy's are
(a pane of commands, a pane of a list that scrolls, a pane describing what the cursor is on) is best one window
a pane: the commands and the list as one emit each, a line an entry, emitted again only when the list scrolls;
the description as its own text each time the cursor moves to another entry (its `id` the entry's, so moving
back is a reread). A script that can't tell a menu from a page leaves menus out: a menu read as dialogue is worse
than one not read, since a host shows it among the story.

### `reader.layout`

Says where the text last emitted for `window` is drawn, so a player can point at a word on the picture.

```lua
reader.layout("message", {
    space  = {640, 480},                       -- the coordinates' own width and height
    box    = {32, 320, 576, 128},              -- the window: x, y, width, height (optional)
    glyphs = { {48, 336, 24, 24}, {72, 336, 24, 24}, false, {48, 364, 24, 24} },
})
```

- `glyphs` has one entry for each code point of the text, in order: its cell, or `false` where nothing is drawn (a
  line break). Give the cell the game steps its pen by, not the glyph's tight outline.
- `space`: give it. Without it the size is the platform's: 1280×720 on `ps1`, `ps2`, `psp` and `dc` and
  400×240 (320×240 below) on `3ds`, as Furoshiki has them; the console's own pixels on the others (`gc` and `wii`
  640×480, `nds` 256×192 on both screens, `gba` 240×160, `sfc` 256×224, `gb` and `gbc` 160×144). On a platform
  not listed here a layout without `space` is an error. *Open: Furoshiki's size for the PSP is taken to be that
  of "the PlayStations", and its DS size isn't known.*
- `screen = "bottom"` on a console with two screens; `"top"` is the default.
- `earlier` (from level 2 on, optional): the texts said before in this window that still show, so that they can be
  pointed at too: `{ { seq = <what reader.emit returned for it>, glyphs = {…} }, … }`, each with its own `glyphs`
  of one entry for each of its characters, in the layout's `space` and `screen`. `glyphs` beside it stays the
  latest text's. A host gets them oldest first with each text's `seq` and `id`; one without a cell left, or that
  wasn't said in this window, is left out. They go by `seq`, not `id`: the same words said twice have one `id`.
  A layout says all that shows: without `earlier`, only the latest text does.
- Report a layout again when it changes, not every frame. Close it with `reader.layout(window, nil)` when the
  window closes or shows something else.
- It returns true when taken, false when no text was emitted for that window.

Check a layout on the frames of a harness session before a pull request: `yomikata layout-check <script> <snaps…>`
runs the script over the snaps in the order of their frames and draws the boxes it gives on each frame (a scratch
folder: they are the game's pictures). Each box is held against the others of its character, at other places: a
character is drawn alike each time, so a box that shows another picture, or cuts through ink, is a miss. A frame
drawn a pixel off from the others (a screen that shakes) gives "1 px off" for its boxes; text over a picture is told
by its own colour. Two boxes of one window over most of the same cell are both "stacked", a miss: each may show its
character's picture (a repeat boxed at its first place), but one of them is on another character's. It prints
a table of counts and a verdict for each screen, without game text, for the pull request.

A font whose shadow or outline runs past its pen's cell into the next (a glyph filling its cell, its shadow a pixel
or two beyond) would have every box "cut". Give the script a line `-- layout-check: bleed N` (N pixels, in its
layouts' space; `--bleed N` overrides it): each box's picture is then taken N pixels in from its sides, and ink is
cut only where it runs on past the box grown by N into open ground, not into another box. Keep the boxes the pen's
cell. A bleed of N can't see a box N pixels off, and between boxes side by side only a picture that changes with
its neighbours tells a box put across two cells: use the smallest bleed that clears the shadow.

A snap the harness takes with a script loaded also keeps the layouts the script has open at that moment (its .json's
`layouts`: each window's space, box and glyphs with the text they box). `yomikata layout-check --live <script>
<snaps…>` judges those instead of running the script again: for a script that reads a page as it is typed, which the
snaps of the moments after can't make say it again, or snaps too large to take every few frames. A snap without
`layouts` (taken with no script, or by an older harness) shows as "not recorded".

A memory-only script often can't know the cells: the game works them out as it draws. Then it says
`-- reader: no layout <why>`, and the host falls back on what it does without one.

## `mem`

Addresses are the game's own, as its code uses them. Reads never fail hard: where memory isn't there, a number is
nil and a string is shorter, or empty.

| | |
|---|---|
| `mem.u8(a)`, `mem.u16(a)`, `mem.u32(a)`, `mem.u64(a)`, `mem.s32(a)`, `mem.f32(a)`, `mem.f64(a)` | Little-endian. nil unless every byte is there |
| `mem.u16be(a)`, `mem.u32be(a)`, `mem.u64be(a)`, `mem.s16be(a)`, `mem.s32be(a)`, `mem.f32be(a)`, `mem.f64be(a)` | **Added.** The same, big-endian |
| `mem.s8(a)`, `mem.s16(a)` | **Added.** Signed, little-endian |
| `mem.w8`, `mem.w16`, `mem.w32`, `mem.w64` | Always an error (read-only) |
| `mem.read(a, n)` | Up to `n` bytes as a string (at most 1 MB) |
| `mem.cstr(a [, limit])` | The bytes before the first zero byte (limit 4096 unless given) |
| `mem.wstr(a [, limit])` | The bytes before the first zero 16-bit unit |
| `mem.region(name)` | **Added.** A region by name, or nil (below) |

A script picks the reads that fit its console; nothing is swapped for it, and `mem.cstr` and `mem.read` give
bytes as they lie in memory.

### Address spaces

| Platform | Main memory | |
|---|---|---|
| `ps1` | `0x80000000`, 2 MB | The mirrors at `0x00000000` and `0xA0000000` read the same |
| `ps2` | `0x00000000`, 32 MB | |
| `psp` | `0x08000000`, up to 64 MB | |
| `gc` | `0x80000000`, 24 MB | Big-endian |
| `wii` | `0x80000000`, 24 MB, and `0x90000000`, 64 MB | Big-endian |
| `nds` | `0x02000000`, 4 MB | Only main memory in play. A harness snap also keeps `vram`, `oam` and `io` (the display registers) from the core's savestate, for checks afterwards (docs/harness.md); a script mustn't rest on them |
| `gba` | `0x02000000`, 256 KB, and `0x03000000`, 32 KB | The video memory at `0x06000000` (96 KB, the region `vram`) and the sprite table at `0x07000000` (1 KB, OAM: 128 sprites of 8 bytes, the region `oam`), where mGBA's map gives them: for a game that draws each character as a sprite of its own. The I/O registers at `0x04000000` (1 KB, the region `io`), where the map gives them whole: BLDCNT at `0x04000050` and BLDY at `0x04000054` say when the screen fades. Read at those addresses over a snap too |
| `sfc` | `0x7E0000`, 128 KB | And the cartridge, where the core maps it (below) |
| `gb`, `gbc` | `0xC000`, 8 KB | And the cartridge, whole, at `0x01000000` on (below). The I/O registers and high RAM at `0xFF00`-`0xFFFF` where the core maps them (mGBA does): LCDC at `0xFF40`, WY and WX at `0xFF4A`, say whether the window layer shows, which a game's copy of the screen in work RAM doesn't. Kept in a snap as the region `io`, and read at those addresses over a snap too |
| `pce-cd` | `0xD0000`, 256 KB: the Super System Card's RAM, then the CD's own (from `0x100000`) | The console's 8 KB at `0x1F0000` too (the region `wram` in a snap). Not `0x0E0000`-`0x0EFFFF`: below |
| `pce` | `0x1F0000`, 8 KB: the console's own RAM (bank `0xF8`), which is all a HuCard has | Where beetle pce_fast's map puts it. The video memory (64 KB) is the region `vram`; the backup RAM (2 KB at `0x1EE000`) is in the map too |
| `3ds` | `0x14000000`, the FCRAM (128 MB; 256 MB on a New 3DS model) | Little-endian. From `azahar_fcram_libretro.so` (docs/harness.md): the linear heap's addresses, the FCRAM page for page; the application's heap at `0x08000000` and the VRAM at `0x1F000000` as the core describes them |
| `saturn` | `0x06000000`, 1 MB (the high work RAM), and `0x00200000`, 1 MB (the low) | Big-endian, as the console has it (mednafen_saturn keeps both as 16-bit words in the host's order; they are put back). The same again past the cache at `0x26000000` and `0x20200000`. The low 1 MB is the region `lwram` in a snap. No video memory: the core gives out neither VDP1's nor VDP2's |
| `n64` | `0x80000000`, 8 MB (the RDRAM; a game without the Expansion Pak uses the first 4) | Big-endian, as the console has it (mupen64plus_next keeps it as 32-bit words in the host's order; they are put back). The same again past the cache at `0xA0000000`. No video memory, and the cartridge isn't given |
| `dc` | `0x8C000000`, 16 MB (the main memory) | Little-endian. The same at `0x0C000000` and `0xAC000000`. flycast gives no video memory |
| `fc` | `0x0000`, 2 KB (the same again at `0x0800`, `0x1000` and `0x1800`) | And the cartridge, whole, at `0x01000000` on (below). A cartridge's work RAM at `0x6000`-`0x7FFF`, where the core maps it (fceumm does, in 1 KB pages), read through its map; kept in a snap as the region `wram`. The video memory (`vram` in a snap) is the two nametables, 2 KB: the screen's tiles. fceumm gives out no video memory as such; the harness takes them where its map puts them |
| `fds` | `0x0000`, 2 KB, as `fc` | And the disk, whole, at `0x01000000` on (below). The Disk System's RAM is `0x6000`-`0xDFFF` (32 KB), but fceumm's map gives only its first 8 KB, `0x6000`-`0x7FFF` (the region `wram` in a snap): a script reading `0x8000` on gets nothing. The nametables as `fc`'s. The core's "save RAM" is the disk side, not RAM |
| `md` | `0xFF0000`, 64 KB | Big-endian, as the console has it: genesis_plus_gx gives its work RAM as 16-bit words in the host's order, with no map, and they are put back. And the cartridge, whole, at `0x01000000` on (below). The VDP's video memory (64 KB, the region `vram`: tiles, the planes' maps, the sprite table, at the VDP's own addresses from 0) only from genesis_plus_gx built with `tools/cores/genesis_plus_gx-video-ram.patch` (the harness image's `genesis_plus_gx_vram_libretro.so`); the official build gives none, and `mem.region("vram")` is then nil. That core keeps it as 16-bit words in the host's order too, and they are put back: a tile's bytes read as the console has them (4 bits a pixel, the leftmost pixel in a byte's high half). From the same core built with `genesis_plus_gx-vdp-map.patch` too, the VDP's colours, vertical scroll and registers, each a region read from 0: `cram` (64 colours, a big-endian word each, 0000BBB0GGG0RRR0), `vsram` (40 big-endian words: plane A's scroll, then plane B's, by twos) and `vdp` (the 32 registers, a byte each: register 2 says where plane A's map is, 13 the horizontal scroll table, 1 whether the screen is on). Where the core has no map of them they are nil |

**A Super Famicom cartridge.** Some games never copy their text into work RAM and draw it straight from the
cartridge, so a script may read the cartridge at the addresses the game itself uses:

- a HiROM cartridge at `0xC00000` on, byte for byte (bank `0xC0` is the file's first 64 KB). Read it through
  these linear addresses, not through its mirrors (`0x40`-`0x7D`, and `0x8000`-`0xFFFF` of banks `0x00`-`0x3F`),
  which a host may not give truly;
- a LoROM cartridge in the upper halves (`0x8000`-`0xFFFF`) of banks `0x00`-`0x3F`: bank `n`'s is the file's
  32 KB at `n x 0x8000`, its header at `0x00FFC0`. Not its other banks or mirrors (`0x40`-`0x7D`, `0x80` on), which
  LoROM maps differ in;
- a script that needs the cartridge checks a read, and where it gets nothing says so once in the log and
  reads nothing. It must not fail: a host may give work RAM alone.

`games/sfc/SFC-A07624CD.lua` is the first to do this. The harness gives these addresses whatever the core: from
the core's map where it has one (bsnes-mercury's does), else from the game's file (snes9x gives no map at all).

**A PC Engine CD's card RAM.** Beetle PCE's map gives the Super System Card's 192 KB with the select bits
`0xFFFD0000`, which by the libretro rule match `0x0D0000`-`0x0DFFFF` and `0x0F0000`-`0x0FFFFF` (its first and third
64 KB, each at its own place) and not `0x0E0000`-`0x0EFFFF`: a script reading there gets nothing, in the harness
as on a host that follows the map. A snap's main memory and the searches over it have all 256 KB, the middle
64 KB too (the harness reads the card's RAM whole for them): what is found there can't be read by a script yet.

**A Game Boy cartridge.** A core shows a script only the two banks the game has switched in, and by the time a
line stands the game may have switched to others. The harness gives the cartridge's file whole at `0x01000000`
on, byte for byte (bank `n` at `0x01000000 + n x 0x4000`). The same rule holds: a script checks a read there, and
where it gets nothing says so once and reads nothing. Bank 0, which the console always shows at `0x0000`-`0x3FFF`
(its header at `0x0134`), may be read there too.

**A Famicom cartridge or disk.** fceumm's map has no program ROM at all (`0x8000`-`0xFFFF` reads nothing), so a
script has nothing there to check its build against or to read text from. The harness gives a Famicom image at
`0x01000000` on, after its 16-byte iNES header and the trainer one may have: the program first (8 KB bank `n` at
`0x01000000 + n x 0x2000`, the last bank the one fixed at `0xE000`), then the CHR. A Disk System image is given
there after its fwNES header (where it has one), side after side (65,500 bytes each). The same rule holds.

**Over a snap.** A snap keeps memory, not the cartridge. Where a script reads one of the cartridges above (a
Super Famicom cartridge as above, a Game Boy's bank 0 at `0x0000`, a Game Boy, Famicom, Disk System or Mega Drive
image at `0x01000000`), the harness's `compare` gives it the loaded game's, over snaps of that game, `yomikata run`
gives it with `--rom` and the game's file, and so does the nightly regression check: a build check on the
cartridge's header holds there as in play. A Super Famicom cartridge is given only as above (no mirrors), so that
what reads over a snap reads in play. A Famicom's nametables (the snap's `vram`) answer at `0x80002000` over a snap,
as in play.

**A Mega Drive cartridge.** genesis_plus_gx gives out no map of the cartridge either. The harness gives it whole at
`0x01000000` on, as the console sees it (byte `n` of the ROM at `0x01000000 + n`; an SMD dump put back in order), so
a script can check its build against the header at `0x01000100`. The same rule holds.

A host maps these onto what its emulator gives out (a libretro core's memory descriptors, or its system RAM at
the base above). Other platforms are added here as their first script arrives.

### Regions

Memory that has no address the game's code would use, or that the host reads another way:

```lua
local vram = mem.region("vram")       -- nil where the host doesn't give it out
local tile = vram.u16(0x5800 + 2 * cell)
```

A region has `size` and the reads of `mem` (`u8` … `read`, the big-endian ones too), taking an offset from its
start. `vram` is laid out per console as `docs/inbox.md` says for a snapshot's `vram` part. A script that can't
do without it says `-- reader: needs vram`; one that can do something without it tests for nil.

The other regions are stretches a platform keeps beside main memory: `iwram` (Game Boy Advance), `wram`
(PC Engine CD), `lwram` (Saturn) and `io` (Game Boy, Game Boy Advance). Over a snap they answer at their console
addresses as well, as they do in play. A Mega Drive's `cram`, `vsram` and `vdp` (the VDP's colours, vertical
scroll and registers) have no console address: like `vram`, they are read from 0 alone.

## `text`

Each takes a string of bytes and gives UTF-8. What doesn't decode is U+FFFD.

| | |
|---|---|
| `text.sjis(bytes)` | Shift-JIS as Windows reads it (cp932) |
| `text.eucjp(bytes)` | EUC-JP |
| `text.utf16le(bytes)`, `text.utf16be(bytes)` | UTF-16 |
| `text.hash(bytes)` | 16 hex digits (64-bit FNV-1a), for `id` |
| `text.len(s)` | Length in code points |

Lua's own `string`, `table`, `math`, `utf8` and `coroutine` are there. A game's own codes, its tags and its
furigana marks are the script's to take out, with those.

## Limits

A script can't open files, reach the network or start anything; `load` takes source text only; `io`, `os`,
`package` and `debug` aren't there.

| | Floor every host gives | Furoshiki |
|---|---|---|
| Lua instructions while loading | 100 million | 500 million |
| Lua instructions in one call of a function | 2 million | 10 million |
| Memory the script holds | 32 MB | 128 MB |

A script written to the floor runs everywhere. Going over ends that call with an error the script's own `pcall`
can't catch; a function that fails five times running is switched off, and the host says so. *The floor is a
first guess, to be measured on a handheld running a GameCube game before it is fixed.*

## What a host provides

- Reads of the game's memory by address, as in "Address spaces", and the named regions it has.
- A tick between frames, with the frame count.
- **A call after a savestate was loaded,** before the next tick. A host that has savestates must make it: the
  script's `on_state_loaded` functions run, and every layout is closed. Without it a script goes on believing
  the line of the moment before the load is on screen.
- The game's id, and its build hash where it can work one out.
- The script's source, and its data files by name.
- A place for what comes out: emitted texts, layouts, the cursor, log lines.

It doesn't provide writes, controller presses or anything of the device.

A host names the platform as this catalog does (`docs/format.md`). Where its own name differs it maps it:
Genkan and RomM say `ngc` for the GameCube, the catalog says `gc`.

The interface is `runtime/include/yomikata_reader.h`; `runtime/README.md` says how to build and embed it.

## Running on Furoshiki

A script that uses only what Furoshiki has runs there as it is. The additions:

- The big-endian and signed reads can be written in Lua over `mem.read` and `string.unpack`. The build puts those
  few lines in front of a script that uses them, each as `mem.u32be = mem.u32be or function …`, so a published
  script brings its own.
- `mem.region` is nil there, which a script must expect anyway; one that says `needs vram` doesn't run.
- Furoshiki has no GameCube, Wii or cartridge consoles today, so this matters first for PS1, PS2, PSP and DS.

## Checking a script

- `yomikata run games/<platform>/<id>.lua <snapshots>` runs a script with the same runtime the apps use, over
  inbox snapshots (`docs/inbox.md`): memory, and video memory as the region `vram` where a snapshot has it. Each
  snapshot gets a reader of its own and a couple of ticks, and what the script emitted is printed as JSON
  lines. That is game text: for a terminal or a scratch folder.
- A snapshot is one moment. What a script does over time (a page turning, a line typing) is checked on a
  recording from `yomikata replay`: `--sequence` takes the snapshots as consecutive moments of one run.
- **The same memory gives the same events.** A script has no clock, and `math.random` and the order `pairs` walks
  a table of strings in are the same in every run, so two runs over one recording must emit the same events, byte for byte; a script that doesn't is wrong
  (it keeps something across a savestate, or reads memory it shouldn't). The runtime's own tests hold it to this.
- A script that takes a layout's place is set beside it: `yomikata compare games/<platform>/<id>.lua
  games/<platform>/<id>.json <snapshots>` reads each snapshot through both and counts how many give the same
  message, speaker and answers. The counts hold no text, and go in the pull request.
- Still to come: counts against the lines a reader saw (`yomikata check` for scripts), and CI's checks of form:
  the script parses; the header lines are there; no `reader.hook` and no writes; a build check exists; against
  empty memory it stops with its "another build" error, inside the limits.

## Notes: Furoshiki's engine and tables

From reading `shared/reader/core` in Furoshiki (GPL-2.0-or-later) and one `.charset` file, for the runtime's plan:

- `lua_api.cpp` (about 950 lines) is the Lua side: the sandbox, the limits, `reader`, `mem`, `text`. About three
  quarters of it is what this page keeps; hooks, registers and writes are about a tenth. It reaches the game only
  through the engine, never the emulator.
- `engine.cpp` (about 900 lines) loads scripts, runs frame functions and stores emits and layouts. About a fifth is
  hooks. Its one tie to the rest of the app is an audio position taken at each emit.
- `text_codec.cpp` (about 250 lines) and its Shift-JIS table are the decoders.
- All of it sits behind a small `Host` class: read memory, list regions, write, log. Only C++20 was seen in these
  files, and Lua is built as C++ so its errors are exceptions.
- So starting the runtime from `lua_api.cpp` and the decoders, with a smaller engine written for it, looks
  practical, and keeps `emit`, `changed`, ids and limits behaving the same. Not read yet: `types.h`, `console.h`,
  `registers.h` and the build files.
- A `.charset` is plain text the script parses itself; `reader.data` only hands it over. So a Thingy `.tbl` works
  the same way with a few lines of Lua in `lib/`, and the catalog's tables stay as they are.

## Open questions

1. `build_id`: which hash Furoshiki uses per console.
2. 3DS ids: title id or product code.
3. Whether Furoshiki's checker accepts header lines it doesn't know.
4. Default `space`: Furoshiki's sizes for the PSP and the DS.
5. The limits' floor, once measured.
