"""A DS snap keeps the video memory, sprite tables and display registers, taken from melonDS DS's savestate
(harness/dsstate.py): a state built here in melonDS's version-14 layout, no game's."""

import gzip
import struct

import pytest

from test_harness import FakeMachine

from yomikata.harness import dsstate
from yomikata.harness.machine import Machine, region_starts
from yomikata.harness.session import Roots, Session
from yomikata import snapfile


def section(magic: bytes, body: bytes) -> bytes:
    return magic + struct.pack("<I", 16 + len(body)) + bytes(8) + body


def engine(dispcnt: int, seed: int) -> bytes:
    """A 2D engine's 145-byte body with recognisable values where the registers are."""
    body = bytearray(145)
    struct.pack_into("<I", body, 0, dispcnt)
    struct.pack_into("<4H", body, 19, *(seed + k for k in range(4)))            # BGCNT
    struct.pack_into("<4H", body, 27, *(0x100 + seed + k for k in range(4)))    # BGHOFS
    struct.pack_into("<4H", body, 35, *(0x200 + seed + k for k in range(4)))    # BGVOFS
    struct.pack_into("<2i", body, 43, 0x11111, 0x22222)                         # BG2X, BG3X
    struct.pack_into("<2i", body, 51, 0x33333, 0x44444)                         # BG2Y, BG3Y
    struct.pack_into("<2h", body, 91, 256, 128)                                 # PA of BG2, BG3
    struct.pack_into("<2h", body, 103, -256, 64)                                # PD of BG2, BG3
    body[115:119] = bytes([0x3F, 0x1F, 0x0F, 0x07])                             # WININ, WINOUT
    struct.pack_into("<HH", body, 136, 0x3748, 0x0810)                          # BLDCNT, BLDALPHA
    body[140:143] = bytes([16, 8, 12])                                          # EVA, EVB, EVY
    return bytes(body)


def made_state(version=14, bright=(0x8010, 0x4004)) -> bytes:
    gpu = bytearray(dsstate.OAM_AT + dsstate.OAM_SIZE + dsstate.VRAM_SIZE + 300)
    struct.pack_into("<HH", gpu, dsstate.BRIGHT_AT, *bright)
    gpu[dsstate.PALETTE_AT:dsstate.PALETTE_AT + 2] = b"\x1f\x00"
    for k in range(256):                                                         # both sprite tables
        struct.pack_into("<HHH", gpu, dsstate.OAM_AT + 8 * k, k, 0x4000 | k, 0x1000 + k)
    vram = dsstate.OAM_AT + dsstate.OAM_SIZE
    gpu[vram:vram + 4] = b"BKA0"
    gpu[vram + dsstate.VRAM_SIZE - 4:vram + dsstate.VRAM_SIZE] = b"BKI9"
    body = (section(b"NDSG", bytes(4) + bytes(64)) + section(b"GPUG", bytes(gpu))
            + section(b"GP2A", engine(0x00011D18, 0x10)) + section(b"GP2B", engine(0x80211810, 0x20))
            + section(b"GP3D", bytes(32)))
    return b"MELN" + struct.pack("<HHI", version, 0, 16 + len(body)) + bytes(4) + body


def test_the_registers_land_at_their_console_offsets():
    r = dsstate.regions(made_state())
    io = r["io"]
    assert len(io) == 0x1070
    assert struct.unpack_from("<I", io, 0x000)[0] == 0x00011D18
    assert struct.unpack_from("<I", io, 0x1000)[0] == 0x80211810
    assert struct.unpack_from("<4H", io, 0x008) == (0x10, 0x11, 0x12, 0x13)
    assert struct.unpack_from("<4H", io, 0x1008) == (0x20, 0x21, 0x22, 0x23)
    assert struct.unpack_from("<8H", io, 0x010) == (0x110, 0x210, 0x111, 0x211, 0x112, 0x212, 0x113, 0x213)
    assert struct.unpack_from("<hhhhii", io, 0x020) == (256, 0, 0, -256, 0x11111, 0x33333)
    assert struct.unpack_from("<hhhhii", io, 0x030) == (128, 0, 0, 64, 0x22222, 0x44444)
    assert io[0x48:0x4C] == bytes([0x3F, 0x1F, 0x0F, 0x07])
    assert struct.unpack_from("<HH", io, 0x050) == (0x3748, 0x0810) and io[0x054] == 12
    assert struct.unpack_from("<H", io, 0x06C)[0] == 0x8010 and struct.unpack_from("<H", io, 0x106C)[0] == 0x4004
    assert io[0x040:0x048] == bytes(8)                  # the windows' rectangles aren't kept


def test_sprite_tables_and_video_memory():
    r = dsstate.regions(made_state())
    assert len(r["oam"]) == 0x800 and struct.unpack_from("<HHH", r["oam"], 8 * 200) == (200, 0x4000 | 200, 0x1000 + 200)
    assert len(r["vram"]) == 656 * 1024
    assert r["vram"][:4] == b"BKA0" and r["vram"][-4:] == b"BKI9"


@pytest.mark.parametrize("state", [b"", b"not a state at all", made_state(version=12), made_state()[:5000]])
def test_a_state_it_doesnt_know_gives_nothing(state):
    assert dsstate.regions(state) == {}


def test_reads_over_a_snap_answer_at_console_addresses():
    starts = region_starts("nds")
    assert starts["io"] == 0x04000000 and starts["oam"] == 0x07000000
    assert "vram" not in starts                          # banks A to I end to end: read from 0


class FakeDS(FakeMachine):
    """A DS whose core gives its main memory alone, and a savestate in melonDS's layout."""
    taken = 0

    def regions(self):
        return {"dtcm": bytes(16)}

    def save_state(self):
        FakeDS.taken += 1
        return made_state()

    snap_regions = Machine.snap_regions


def test_a_ds_snap_keeps_them_and_frames_dont_take_the_state(tmp_path):
    for name in ("games/nds", "cores", "inbox", "scratch"):
        (tmp_path / name).mkdir(parents=True)
    (tmp_path / "games/nds/Made Up (Japan).nds").write_bytes(b"not a game")
    (tmp_path / "cores/fake_libretro.so").write_bytes(b"not a core")
    s = Session(Roots(tmp_path / "games", tmp_path / "cores", tmp_path / "inbox", tmp_path / "scratch"), FakeDS)
    try:
        s.load("nds/Made Up (Japan).nds", "fake_libretro.so", "nds")
        FakeDS.taken = 0
        s.run(5)
        assert FakeDS.taken == 0
        s.snap("ds-one")
        assert FakeDS.taken == 1
        folder = tmp_path / "scratch/snaps"
        io = snapfile.read(folder / "ds-one.io.gz")
        assert struct.unpack_from("<H", io, 0x06C)[0] == 0x8010
        assert len(snapfile.read(folder / "ds-one.oam.gz")) == 0x800
        assert len(snapfile.read(folder / "ds-one.vram.gz")) == 656 * 1024
        assert (folder / "ds-one.dtcm.gz").is_file()
        assert not list(folder.glob("ds-one*state*"))     # the savestate itself isn't kept
        assert gzip.decompress((folder / "ds-one.io.gz").read_bytes()) == io
    finally:
        s.close()
