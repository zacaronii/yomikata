"""A DS's video memory, sprite table and display registers, taken from melonDS DS's savestate.

melonDS DS gives a frontend the main memory alone (its memory map: main RAM, ITCM, DTCM), so a snap of a DS keeps
none of what the screens are drawn from. Its savestate (`retro_serialize`) has all of it. A snap takes these from
there, for checking a layout afterwards (layout-check, an ink check): sprites, background tiles, a screen blacked
out. They are not given to a script in play, as no DS host can give them (docs/script-api.md).

The savestate is melonDS's own format: "MELN", a version (u16 major, u16 minor), its length and a reserved word
(16 bytes); then sections, each "XXXX", its length (with its 16-byte header) and 8 reserved bytes. Read here, for
version 14 (melonDS DS's), checked against the core's own states:
- "GPUG": 572 bytes of counters (MASTER_BRIGHT of the upper engine at 563, the lower's at 565), the palettes
  (2 KB), the sprite tables (2 KB: the upper engine's 1 KB, then the lower's), then VRAM banks A to I.
- "GP2A" and "GP2B", the two 2D engines: DISPCNT (u32), a latch (12 bytes), three flags, BGCNT (4 x u16), the
  scroll (BGHOFS x 4, BGVOFS x 4), BG2/BG3's reference points and their internal and reload copies, the rotation
  (PA, PB, PC, PD x 2), the windows, WININ/WINOUT, mosaic, BLDCNT, BLDALPHA, EVA, EVB, EVY, and two flags.
A state of another version, or one whose sections aren't where they should be, gives nothing.
"""

from __future__ import annotations

import struct

MAGIC = b"MELN"
VERSION = 14
HEADER = 16
BANKS = (128, 128, 128, 128, 64, 16, 16, 32, 16)        # VRAM A to I, in KB: 656 KB, as an inbox snapshot's
VRAM_SIZE = sum(BANKS) * 1024
PALETTE_AT, BRIGHT_AT = 572, 563                        # in GPUG's body
OAM_AT = PALETTE_AT + 2048
ENGINE_BODY = 145                                       # GP2A's and GP2B's body, at version 14
IO_START, IO_SIZE = 0x04000000, 0x1070                  # both engines' registers, the lower's 0x1000 on
OAM_START, OAM_SIZE = 0x07000000, 0x800


def sections(state: bytes) -> dict[bytes, tuple[int, int]]:
    """Each section's magic -> (where its body starts, its body's length). Empty if this isn't such a state."""
    if len(state) < HEADER or state[:4] != MAGIC:
        return {}
    out, pos = {}, HEADER
    while pos + HEADER <= len(state):
        magic = state[pos:pos + 4]
        length = struct.unpack_from("<I", state, pos + 4)[0]
        if length < HEADER or pos + length > len(state):
            break
        out[magic] = (pos + HEADER, length - HEADER)
        pos += length
    return out


def _engine(state: bytes, at: int, bright: bytes) -> bytes:
    """One 2D engine's registers at their console offsets (0x000-0x06F), from its section's body at `at`."""
    out = bytearray(0x70)
    body = state[at:at + ENGINE_BODY]
    out[0x00:0x04] = body[0:4]                          # DISPCNT
    out[0x08:0x10] = body[19:27]                        # BG0CNT-BG3CNT
    for k in range(4):                                  # BGkHOFS, BGkVOFS
        out[0x10 + 4 * k:0x12 + 4 * k] = body[27 + 2 * k:29 + 2 * k]
        out[0x12 + 4 * k:0x14 + 4 * k] = body[35 + 2 * k:37 + 2 * k]
    for k in range(2):                                  # BG2 and BG3: PA, PB, PC, PD, X, Y
        base = 0x20 + 0x10 * k
        for n, src in enumerate((91, 95, 99, 103)):
            out[base + 2 * n:base + 2 * n + 2] = body[src + 2 * k:src + 2 * k + 2]
        out[base + 8:base + 12] = body[43 + 4 * k:47 + 4 * k]
        out[base + 12:base + 16] = body[51 + 4 * k:55 + 4 * k]
    out[0x48:0x4C] = body[115:119]                      # WININ, WINOUT
    out[0x50:0x54] = body[136:140]                      # BLDCNT, BLDALPHA
    out[0x54] = body[142]                               # BLDY (EVY)
    out[0x6C:0x6E] = bright                             # MASTER_BRIGHT
    return bytes(out)


def regions(state: bytes) -> dict[str, bytes]:
    """`vram` (banks A to I, 656 KB), `oam` (both sprite tables, 2 KB, at 0x07000000) and `io` (the display
    registers at 0x04000000, the lower engine's from 0x04001000; what isn't kept reads 0), or {} for a state this
    doesn't know."""
    if len(state) < HEADER or struct.unpack_from("<H", state, 4)[0] != VERSION:
        return {}
    found = sections(state)
    if not all(m in found for m in (b"GPUG", b"GP2A", b"GP2B")):
        return {}
    gpu, gpu_length = found[b"GPUG"]
    if gpu_length < OAM_AT + OAM_SIZE + VRAM_SIZE:
        return {}
    if found[b"GP2A"][1] != ENGINE_BODY or found[b"GP2B"][1] != ENGINE_BODY:
        return {}
    io = bytearray(IO_SIZE)
    io[0x000:0x070] = _engine(state, found[b"GP2A"][0], state[gpu + BRIGHT_AT:gpu + BRIGHT_AT + 2])
    io[0x1000:0x1070] = _engine(state, found[b"GP2B"][0], state[gpu + BRIGHT_AT + 2:gpu + BRIGHT_AT + 4])
    vram_at = gpu + OAM_AT + OAM_SIZE
    return {"vram": state[vram_at:vram_at + VRAM_SIZE], "oam": state[gpu + OAM_AT:gpu + OAM_AT + OAM_SIZE],
            "io": bytes(io)}
