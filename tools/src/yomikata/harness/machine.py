"""What the harness plays: a libretro core with a game in it, seen as memory, a picture and buttons."""

from __future__ import annotations

import gzip
from pathlib import Path

from ..layout import RAM_BASE
from ..run import MIRRORS, PLATFORM_ALIASES

RAM_BASES = {**RAM_BASE, "wii": 0x80000000}
# Consoles whose memory is big-endian, as a script reads it here.
BIG_ENDIAN = ("gc", "wii", "saturn", "n64", "md")
# Where a core's "system RAM" isn't the console's main memory: the stretch of the core's memory map that is,
# by its start, and others worth having beside it, as regions. mGBA gives the 32 KB in the CPU as system RAM;
# a Game Boy Advance game's data is in the 256 KB on the board (as a snapshot of one has it, inbox.py).
MAIN_STRETCH = {"gba": 0x02000000}
# A region's name is the file a snap keeps it in beside the main memory's (<snap>.ram.gz), so none is "ram".
OTHER_STRETCHES = {"gba": {"iwram": 0x03000000}, "pce-cd": {"wram": 0x1F0000}, "nds": {"dtcm": 0x0E000000}}
# Main memory made of stretches that follow one another: a PC Engine CD's Super System Card RAM (192 KB at
# 0xD0000) runs on into the CD's own RAM (64 KB at 0x100000), where a CD game keeps what it loads. Read whole
# here; a script reads through the core's map, which leaves out the card's middle 64 KB (docs/script-api.md).
JOINED = {"pce-cd": (0xD0000, 0x100000)}
# A Game Boy's cartridge, whole: a core shows only the two banks switched in now, and a game that draws its text
# straight from the cartridge has switched to others by the time a line stands. The file is given to scripts
# at this address on, byte for byte (docs/script-api.md).
# A Famicom's program ROM isn't in fceumm's map at all (0x8000-0xFFFF reads nothing), so its image is given the
# same way: after its 16-byte iNES header (and a trainer), the program then the CHR. A Disk System's disk image
# after its fwNES header, side after side. A Mega Drive's whole: genesis_plus_gx gives out no map of it.
CARTRIDGE = {"gb": 0x01000000, "gbc": 0x01000000, "fc": 0x01000000, "fds": 0x01000000, "md": 0x01000000}
# Consoles whose core gives the cartridge in play at the console's own address (so the harness needn't), which a
# read over a snap must give there too: a Game Boy Advance's file, byte for byte, at 0x08000000.
NATIVE_CARTRIDGE = {"gba": 0x08000000}


def cartridge_image(platform: str, data: bytes) -> bytes:
    """The bytes a script finds at CARTRIDGE: a Game Boy's file as it is; a Famicom's without its iNES header and
    trainer; a Disk System's without its fwNES header; a Mega Drive's as the console sees it (an SMD dump put back in
    order). A file without a header is taken as it is."""
    from ..identify import FWNES_MAGIC, INES_MAGIC
    if platform == "fc" and data[:4] == INES_MAGIC:
        return data[16 + (512 if data[6] & 0x04 else 0):]
    if platform == "fds" and data[:4] == FWNES_MAGIC:
        return data[16:]
    if platform == "md":
        from ..identify import md_unpack
        return md_unpack(data)
    return data
def rom_reader(platform: str, data: bytes):
    """The cartridge as a script reads it, for reading over snaps (which keep memory, not the cartridge): a
    function of a console address and a size giving the bytes there, b"" where the cartridge isn't. For the
    consoles in CARTRIDGE, the image at that address; for those in NATIVE_CARTRIDGE, the file at the console's own
    address, as the core gives it in play. A Super Famicom's as docs/script-api.md promises a script:
    a HiROM cartridge at 0xC00000 on, byte for byte, and no more (not its mirrors, which a host may not give
    truly); a LoROM one in the upper halves of banks 0x00-0x3F, as every LoROM map gives it. A Game Boy's bank 0
    at 0x0000 as well, as the console always shows it. So that what reads over a snap reads in play.
    None for a console it doesn't cover."""
    platform = PLATFORM_ALIASES.get(platform, platform)
    fixed = None                                    # a bank the console itself always shows: (address, image)
    if platform in CARTRIDGE:
        image, start = cartridge_image(platform, data), CARTRIDGE[platform]
        if platform in ("gb", "gbc"):
            fixed = (0x0000, image[:0x4000])        # bank 0, at 0x0000-0x3FFF: its header at 0x0134
    elif platform in NATIVE_CARTRIDGE:
        image, start = data, NATIVE_CARTRIDGE[platform]
    elif platform == "sfc":
        from ..identify import DiscError, sfc_layout
        try:
            image, _, hirom = sfc_layout(data)
        except DiscError:
            return None
        if not hirom:
            return _lorom(image)
        image, start = image[:0x400000], 0xC00000
    else:
        return None

    def read(address: int, size: int) -> bytes:
        if fixed is not None and fixed[0] <= address < fixed[0] + len(fixed[1]):
            at = address - fixed[0]
            return fixed[1][at:at + size]
        at = address - start
        return image[at:at + size] if 0 <= at < len(image) else b""
    return read


def _lorom(image: bytes):
    """A LoROM cartridge as every LoROM map gives it: the upper half (0x8000-0xFFFF) of banks 0x00-0x3F is the
    file's 32 KB at bank x 0x8000 (its header at 0x00FFC0). Not the other banks or mirrors, which maps differ in."""
    def read(address: int, size: int) -> bytes:
        bank, low = address >> 16, address & 0xFFFF
        if bank > 0x3F or low < 0x8000:
            return b""
        at = bank * 0x8000 + (low - 0x8000)
        return image[at:at + min(size, 0x10000 - low)] if at < len(image) else b""
    return read


def spc7110_clock(now: float | None = None) -> bytes:
    """An SPC7110 cartridge's clock (the Epson RTC-4513) as snes9x keeps it (RETRO_MEMORY_RTC, 20 bytes): a digit a
    byte for seconds, minutes, hours, day, month and year (each ones then tens), the weekday, three control
    registers left clear (the clock running), then the moment it was set as a 32-bit time, low byte first; set to
    `now` (UTC)."""
    import time as _time
    now = _time.time() if now is None else now
    t = _time.gmtime(now)
    digits = []
    for value in (t.tm_sec, t.tm_min, t.tm_hour, t.tm_mday, t.tm_mon, t.tm_year % 100):
        digits += [value % 10, value // 10]
    weekday = (t.tm_wday + 1) % 7                         # Sunday 0
    return bytes(digits + [weekday, 0, 0, 0]) + (int(now) & 0xFFFFFFFF).to_bytes(4, "little")


def with_rom(read, rom):
    """A read over a snap's memory that answers from the cartridge (rom_reader) where the memory has nothing."""
    if rom is None:
        return read

    def both(address: int, size: int) -> bytes:
        return read(address, size) or rom(address, size)
    return both


# A Game Boy's I/O registers and high RAM (0xFF00-0xFFFF), where the core maps them (mGBA does): the LCD's
# registers say what the screen shows (LCDC at 0xFF40: the window on or off, which map; WY and WX at 0xFF4A
# where it is), which the game's copy of the screen in work RAM doesn't. Read through the core's map, and kept
# in a snap as the region `io`, answering at its own addresses there too (docs/script-api.md). A Game Boy
# Advance's I/O registers (1 KB at 0x04000000, where mGBA's map gives them) likewise: they say how the screen is
# blended (BLDCNT, BLDY: a fade to black or white), which nothing in its RAM does. Kept only where the map gives
# them whole as one stretch, as the sprite table is.
IO = {"gb": (0xFF00, 0x100), "gbc": (0xFF00, 0x100), "gba": (0x04000000, 0x400)}
WHOLE_IO = {"gba"}
# A Game Boy Advance's sprite table (OAM: 128 sprites, 8 bytes each), where a game that draws each character as a
# sprite of its own places them (Ougon no Taiyou); a stretch of the core's map, kept in a snap as the region
# `oam`. Its video memory, the region `vram` already, answers at the console's address over a snap as well.
SPRITE_TABLE = {"gba": (0x07000000, 0x400)}
VIDEO_AT = {"gba": 0x06000000}
IO_REGISTERS = 0x80                     # the I/O registers' part of it, without which the region isn't kept
# Stretches a core maps in pages, read whole across them and kept as a region: fceumm gives 0x6000-0x7FFF in
# 1 KB pages, a cartridge's work RAM on a Famicom and the first 8 KB of the Disk System's 32 KB (its 0x8000-
# 0xDFFF it doesn't give). And the Famicom's video memory, which the core doesn't give out as such: its two
# nametables (the screen's tiles, 2 KB) where its map puts them, at an address of the core's own.
PAGED = {"fc": {"wram": (0x6000, 0x2000)}, "fds": {"wram": (0x6000, 0x2000)}}
MAPPED_VIDEO = {"fc": (0x80002000, 0x800), "fds": (0x80002000, 0x800)}
# Regions a snap takes from the core's savestate, at their console addresses (dsstate.py): a DS's sprite tables and
# display registers, beside its video memory (read from 0). Only in snaps, for checks: not given in play.
FROM_STATE = {"nds": {"oam": 0x07000000, "io": 0x04000000}}
# A core whose "system RAM" is more than one of the console's stretches, kept as 16-bit words in the host's
# order: mednafen_saturn gives the Saturn's work RAM so, the low 1 MB (0x00200000) and then the high 1 MB
# (0x06000000), each pair of bytes swapped; mupen64plus_next gives the N64's RDRAM (8 MB, 0x80000000 on) as
# 32-bit words, each one's four bytes reversed. Here they are read at the console's own addresses and in its
# order (big-endian): the first stretch as main memory, the others as regions ("lwram" on a Saturn). Each
# entry: the console's address, where it starts in the core's system RAM, its length, its region's name.
WORDS = {"saturn": ((0x06000000, 0x100000, 0x100000, None), (0x00200000, 0, 0x100000, "lwram")),
         "n64": ((0x80000000, 0, 0x800000, None),),
         "md": ((0xFF0000, 0, 0x10000, None),)}       # genesis_plus_gx: the 64 KB of work RAM, no map
WORD_SIZE = {"saturn": 2, "n64": 4, "md": 2}
# Video memory a core keeps as words in the host's order: genesis_plus_gx (built with tools/cores'
# genesis_plus_gx-video-ram.patch, which gives its VDP's 64 KB out) writes the VDP's VRAM a 16-bit word at a time
# through a uint16 pointer, so on a little-endian host each word's two bytes are swapped against the console's.
# They are put back, as the work RAM's are: a script reads a tile's bytes in the console's order.
VIDEO_WORDS = {"md": 2}
# A Mega Drive's VDP beside its video memory: the colours (CRAM, 64), the vertical scroll (VSRAM, 40 words) and
# the registers (24 used of 32), which say where the planes are, how far they scroll and when the screen fades or
# is off. genesis_plus_gx built with tools/cores' genesis_plus_gx-vdp-map.patch describes them in its map at
# addresses of no console's: each a region of its own in a snap, read from 0, put in the console's order (CRAM a
# word a colour, 0000BBB0GGG0RRR0, from the core's 9 bits; VSRAM's words big-endian). Its name: start in the
# core's map, length kept, and how its bytes are put back.
VDP_PARTS = {"md": {"cram": (0x80C00000, 0x80, "colours"), "vsram": (0x80C10000, 0x50, "words"),
                    "vdp": (0x80C20000, 0x20, None)}}


def _flip(raw: bytes, size: int) -> bytes:
    """Each `size`-byte word of `raw` with its bytes reversed (its own inverse)."""
    out = bytearray(len(raw))
    for k in range(size):
        out[k::size] = raw[size - 1 - k::size]
    return bytes(out)


def _vdp_part(raw: bytes, kept: str | None) -> bytes:
    """A part of a Mega Drive's VDP as the console has it, from the core's words in the host's order."""
    if kept == "words":
        return _flip(raw, 2)
    if kept == "colours":               # the core keeps a colour as 9 bits, BBBGGGRRR
        out = bytearray()
        for k in range(0, len(raw) - 1, 2):
            c = raw[k] | raw[k + 1] << 8
            out += (((c & 0x1C0) << 3) | ((c & 0x038) << 2) | ((c & 0x007) << 1)).to_bytes(2, "big")
        return bytes(out)
    return raw


def region_names(platform: str) -> set[str]:
    """Every region a platform's snaps may keep: those at console addresses, `vram`, and those read from 0."""
    return {"vram", *region_starts(platform), *VDP_PARTS.get(platform, {})}


def region_starts(platform: str) -> dict[str, int]:
    """A platform's regions beside main memory, by name, at the console address each starts at."""
    out = dict(OTHER_STRETCHES.get(platform, {}))
    out.update({name: start for start, _, _, name in WORDS.get(platform, ())[1:]})
    if platform in IO:
        out["io"] = IO[platform][0]
    if platform in SPRITE_TABLE:
        out["oam"] = SPRITE_TABLE[platform][0]
    if platform in VIDEO_AT:
        out["vram"] = VIDEO_AT[platform]
    if platform in MAPPED_VIDEO:
        out["vram"] = MAPPED_VIDEO[platform][0]     # a Famicom's nametables, where the core's map puts them
    out.update({name: start for name, (start, _) in PAGED.get(platform, {}).items()})
    out.update(FROM_STATE.get(platform, {}))
    return out


# The same memory again past the CPU's cache: where those addresses begin, and how far below them the cached
# ones are. The Saturn's SH-2 at 0x20000000 on; the N64's MIPS at 0xA0000000 (KSEG1) for 0x80000000 (KSEG0).
UNCACHED = {"saturn": (0x20000000, 0x20000000), "n64": (0xA0000000, 0x20000000)}


def stretch(maps: list[tuple[int, int, int]], start: int) -> tuple[int, int, int] | None:
    """The stretch of a core's memory map that begins at `start`: (start, length, pointer), or None."""
    return next((m for m in maps if m[0] == start and m[1]), None)
WARM_UP = 300


# The game's own screen inside a bigger picture, where the core's size for it can't be gone by: a Game Boy game
# with a Super Game Boy border is 160x144 in the middle of 256x224.
GAME_SCREEN = {"gb": (160, 144), "gbc": (160, 144)}


def game_screen(frame, size):
    """The part of `frame` the game itself draws: `size` (width, height) in its middle, where the frame is bigger
    in a way a border makes it. A frame the size's whole multiple each way (a picture drawn twice as big), not
    bigger, or no size known, is all of it."""
    if frame is None or not size:
        return frame
    height, width = frame.shape[:2]
    w, h = size
    if not (0 < w <= width and 0 < h <= height) or (width % w == 0 and height % h == 0):
        return frame
    x, y = (width - w) // 2, (height - h) // 2
    return frame[y:y + h, x:x + w]


class Machine:
    """A core with a game loaded. `platform` is the catalog's name for the console."""

    def __init__(self, core_path: Path, game: Path, platform: str, system_dir: Path, options: dict[str, str] | None = None):
        from ..replay.libretro import Core
        self.platform = PLATFORM_ALIASES.get(platform, platform)
        self.core = Core(core_path, system_dir, options)
        self.core.load_game(game)
        data = Path(game).read_bytes() if self.platform in CARTRIDGE or self.platform == "sfc" else b""
        self.cartridge = cartridge_image(self.platform, data) if self.platform in CARTRIDGE else b""
        # The cartridge for reading over snaps of this game (compare): they keep memory, not the cartridge.
        self.rom = rom_reader(self.platform, data) if data else None
        self.frames = 0
        # A core that draws with the card can't be loaded a second time in one process: the second load never
        # comes back (seen with Dolphin).
        self.once = self.core.hw is not None

    def run(self, frames: int, buttons: set[str], stick: tuple[float, float]) -> None:
        self.core.run(frames, buttons, stick)
        self.frames += frames

    def disc_info(self) -> dict | None:
        """The core's discs, if it gave a way to change them: how many, which is in, and their labels."""
        core = self.core
        if getattr(core, "discs", None) is None:
            return None
        return {"count": core.disc_count(), "index": core.disc_index(), "labels": core.disc_labels()}

    def reset(self) -> None:
        """The console's reset button: the game starts again; save RAM and a cartridge's clock are kept."""
        self.core.reset()

    def disc(self, index: int, frames: int) -> None:
        """Changes discs as a player does: the tray open for `frames` frames, the disc put in, `frames` more before it
        is closed."""
        core = self.core
        if getattr(core, "discs", None) is None:
            raise RuntimeError("this core gave no way to change discs")
        if not 0 <= index < core.disc_count():
            raise RuntimeError(f"no disc {index}: the core has {core.disc_count()}")
        core.eject(True)
        self.run(frames, set(), (0.0, 0.0))
        if not core.discs.set_image_index(index):
            raise RuntimeError(f"the core didn't take disc {index}")
        self.run(frames, set(), (0.0, 0.0))
        core.eject(False)

    def saves(self) -> dict[str, bytes]:
        """What a battery keeps, as a frontend writes it to files: save RAM ("srm") and a cartridge's clock
        ("rtc"), where the core gives them."""
        from ..replay.libretro import MEMORY_RTC, MEMORY_SAVE_RAM
        out = {"srm": self.core.memory(MEMORY_SAVE_RAM), "rtc": self.core.memory(MEMORY_RTC)}
        return {k: v for k, v in out.items() if v}

    def restore_saves(self, kept: dict[str, bytes], now: float | None = None) -> dict[str, int]:
        """Puts kept save RAM and clock back, as a frontend does after loading the game. A Super Famicom SPC7110
        cartridge with its clock (Tengai Makyou Zero) and no clock kept gets one set to `now` (the host's time):
        all zeros is a day 0 of month 0, which the game's own check calls broken."""
        from ..replay.libretro import MEMORY_RTC, MEMORY_SAVE_RAM
        put = {}
        if kept.get("srm"):
            put["srm"] = self.core.set_memory(MEMORY_SAVE_RAM, kept["srm"])
        clock = kept.get("rtc") or (spc7110_clock(now) if self._spc7110_clock() else b"")
        if clock:
            put["rtc"] = self.core.set_memory(MEMORY_RTC, clock)
        return put

    def _spc7110_clock(self) -> bool:
        rom = getattr(self, "rom", None)
        return self.platform == "sfc" and rom is not None and rom(0xC0FFD6, 1) == b"\xF9"

    def close(self) -> None:
        """Ends the core (unload, deinit)."""
        self.core.close()

    def picture(self):
        return self.core.frame_rgb()

    def screen(self):
        """The game's own screen: the picture without a border around it (a Super Game Boy's), by the
        platform's size for it or the core's."""
        return game_screen(self.picture(), GAME_SCREEN.get(self.platform) or getattr(self.core, "base", None))

    def ram(self) -> tuple[int, bytes]:
        """Main memory: the address of its first byte, and its bytes."""
        import ctypes as C
        if self.platform in WORDS:
            start, at, length, _ = WORDS[self.platform][0]
            return start, self._words(at, length)
        main = stretch(self.core.maps, MAIN_STRETCH[self.platform]) if self.platform in MAIN_STRETCH else None
        if main:
            return main[0], C.string_at(main[2], main[1])
        parts = [stretch(self.core.maps, start) for start in JOINED.get(self.platform, ())]
        if parts and all(parts) and all(a[0] + a[1] == b[0] for a, b in zip(parts, parts[1:])):
            return parts[0][0], b"".join(C.string_at(p[2], p[1]) for p in parts)
        base = self.core.ram_base()
        return (RAM_BASES.get(self.platform, 0) if base is None else base), self.core.ram()

    def read(self, address: int, size: int) -> bytes:
        """Bytes at one of the console's addresses without copying all of memory; fewer where memory ends."""
        import ctypes as C
        from ..replay.libretro import MEMORY_SYSTEM_RAM
        at = address - CARTRIDGE.get(self.platform, 1 << 40)
        if self.cartridge and 0 <= at < len(self.cartridge):
            return self.cartridge[at:at + size]
        if self.platform in WORDS:
            found = self._in_words(address)
            if not found:
                return b""
            offset, left = found
            return self._words(offset, max(0, min(size, left)))
        if self.core.maps:                      # where the core says its memory is; a core may say it at
            data = self.core.read(address, size)        # other addresses than the game uses (PS1: from 0)
            if data:
                return data
        ptr = self.core.lib.retro_get_memory_data(MEMORY_SYSTEM_RAM)
        length = self.core.lib.retro_get_memory_size(MEMORY_SYSTEM_RAM)
        for start in (RAM_BASES.get(self.platform, 0), *self.mirrors()):
            at = address - start
            if ptr and 0 <= at < length:
                return C.string_at(ptr + at, max(0, min(size, length - at)))
        # A core that gives no map of the cartridge (snes9x gives none at all): the cartridge from the game's
        # file, at the addresses a script reads it at (rom_reader), as over a snap.
        rom = getattr(self, "rom", None)
        return rom(address, size) if rom is not None else b""

    def write(self, address: int, data: bytes) -> int:
        """Puts bytes at one of the console's addresses, in main memory; gives how many fitted."""
        import ctypes as C
        from ..replay.libretro import MEMORY_SYSTEM_RAM
        if self.platform in WORDS:
            found = self._in_words(address)
            if not found:
                return 0
            offset, left = found
            size = max(0, min(len(data), left))
            if size:
                w = WORD_SIZE[self.platform]
                first, last = offset // w * w, -(-(offset + size) // w) * w   # whole words around the bytes
                words = bytearray(self._words(first, last - first))
                words[offset - first:offset - first + size] = data[:size]
                ptr = self.core.lib.retro_get_memory_data(MEMORY_SYSTEM_RAM)
                C.memmove(ptr + first, _flip(bytes(words), w), len(words))
            return size
        for start, length, ptr in self.core.maps:
            if start <= address < start + length:
                size = max(0, min(len(data), start + length - address))
                C.memmove(ptr + (address - start), data, size)
                return size
        ptr = self.core.lib.retro_get_memory_data(MEMORY_SYSTEM_RAM)
        length = self.core.lib.retro_get_memory_size(MEMORY_SYSTEM_RAM)
        for start in (RAM_BASES.get(self.platform, 0), *self.mirrors()):
            at = address - start
            if ptr and 0 <= at < length:
                size = max(0, min(len(data), length - at))
                C.memmove(ptr + at, data, size)
                return size
        return 0

    def core_options(self) -> dict[str, dict]:
        """The core's options as it declares them: what each is, its values (the first is the core's own
        choice), and the value given at load, if one was."""
        out = {}
        for key, said in self.core.variables.items():
            what, _, values = said.partition("; ")
            given = self.core.options.get(key.encode())
            out[key] = {"what": what, "values": values.split("|"), **({"given": given.decode()} if given else {})}
        return out

    def regions(self) -> dict[str, bytes]:
        video = self.core.video_ram()
        if not video and self.platform == "ps1":
            video = self._ps1_video()
        if not video and self.platform in MAPPED_VIDEO:
            video = self._paged(*MAPPED_VIDEO[self.platform]) or None
        if video and self.platform in VIDEO_WORDS:
            video = _flip(video, VIDEO_WORDS[self.platform])
        out = {"vram": video} if video else {}
        for _, at, length, name in WORDS.get(self.platform, ())[1:]:
            out[name] = self._words(at, length)
        import ctypes as C
        for name, start in OTHER_STRETCHES.get(self.platform, {}).items():
            other = stretch(self.core.maps, start)
            if other:
                out[name] = C.string_at(other[2], other[1])
        if self.platform in WHOLE_IO:
            start, length = IO[self.platform]
            registers = stretch(self.core.maps, start)
            if registers and registers[1] >= length:
                out["io"] = C.string_at(registers[2], length)
        elif self.platform in IO:
            # Read a stretch of the core's map at a time: a core gives the registers and the high RAM as
            # stretches of their own (mGBA: 0xFF00-0xFF7F, 0xFF80-0xFFFE, and not 0xFFFF). What none gives is 0.
            start, length = IO[self.platform]
            io, at = bytearray(), start
            while len(io) < length:
                piece = self.read(at, length - len(io))
                if not piece:
                    break
                io += piece
                at += len(piece)
            if len(io) >= IO_REGISTERS:             # the registers at least
                out["io"] = bytes(io) + bytes(length - len(io))
        for name, (start, length) in PAGED.get(self.platform, {}).items():
            data = self._paged(start, length)
            if len(data) == length:
                out[name] = data
        if self.platform in SPRITE_TABLE:
            start, length = SPRITE_TABLE[self.platform]
            table = stretch(self.core.maps, start)
            if table and table[1] >= length:
                out["oam"] = C.string_at(table[2], length)
        for name, (start, length, kept) in VDP_PARTS.get(self.platform, {}).items():
            part = stretch(self.core.maps, start)
            if part and part[1] >= length:
                out[name] = _vdp_part(C.string_at(part[2], length), kept)
        return out

    def _paged(self, start: int, length: int) -> bytes:
        """`length` bytes from `start` through the core's map, a page at a time; as many as it gives."""
        out, at = bytearray(), start
        while len(out) < length:
            piece = self.read(at, length - len(out))
            if not piece:
                break
            out += piece
            at += len(piece)
        return bytes(out)

    def _ps1_video(self) -> bytes | None:
        """A PlayStation core gives out no video memory, but its savestate holds it (vram.py): 1024x512 16-bit
        words. Taken from a state made now, once for each frame it is asked for."""
        from ..vram import StateError, extract_vram
        if getattr(self, "_video_at", None) != self.frames:
            try:
                self._video = extract_vram(self.core.save_state()).vram
            except (StateError, RuntimeError):
                self._video = None
            self._video_at = self.frames
        return self._video

    def _in_words(self, address: int) -> tuple[int, int] | None:
        """Where a console address of a WORDS platform is in the core's system RAM, and how many bytes are
        left from there in its stretch; None outside them."""
        uncached = UNCACHED.get(self.platform)
        if uncached and address & 0xF0000000 == uncached[0]:
            address -= uncached[1]
        for start, at, length, _ in WORDS[self.platform]:
            if start <= address < start + length:
                return at + address - start, start + length - address
        return None

    def _words(self, offset: int, size: int) -> bytes:
        """Bytes of the core's system RAM from `offset`, its words put back in the console's order."""
        import ctypes as C
        from ..replay.libretro import MEMORY_SYSTEM_RAM
        ptr = self.core.lib.retro_get_memory_data(MEMORY_SYSTEM_RAM)
        length = self.core.lib.retro_get_memory_size(MEMORY_SYSTEM_RAM)
        w = WORD_SIZE[self.platform]
        first, last = offset // w * w, min(length // w * w, -(-(offset + size) // w) * w)
        if not ptr or first >= last:
            return b""
        out = _flip(C.string_at(ptr + first, last - first), w)
        return out[offset - first:offset - first + size]

    def mirrors(self) -> tuple[int, ...]:
        return MIRRORS.get(self.platform, ())

    def save_state(self) -> bytes:
        return self.core.save_state()

    def snap_regions(self) -> dict[str, bytes]:
        """The regions a snap keeps: `regions`, and on a DS what only its savestate has (dsstate.py)."""
        out = self.regions()
        if self.platform in FROM_STATE:
            from .dsstate import regions as from_state
            for name, data in from_state(self.save_state()).items():
                out.setdefault(name, data)
        return out

    def load_state(self, state: bytes) -> None:
        # A core that draws with the card isn't fully up in its first frames: a state loaded then is taken
        # and the game stands still (seen with Dolphin at two frames; at 300 it goes on).
        if self.core.hw is not None and self.frames < WARM_UP:
            self.core.run(WARM_UP - self.frames)
        self.core.load_state(gzip.decompress(state) if state[:2] == b"\x1f\x8b" else state)
        self.frames = max(self.frames, WARM_UP if self.core.hw is not None else 0)
