"""Save RAM and a cartridge's clock kept between loads, as a frontend keeps .srm and .rtc files; a Super Famicom
SPC7110 cartridge's clock set to the host's time when none is kept."""

import time

from test_harness import FakeMachine
from yomikata.harness.machine import Machine, spc7110_clock
from yomikata.harness.session import Roots, Session


def test_the_spc7110_clock_is_its_digits_and_the_moment_it_was_set():
    now = time.mktime((2026, 12, 12, 0, 0, 0, 0, 0, 0)) - time.timezone + 3 * 3600 + 25 * 60 + 47
    clock = spc7110_clock(now)
    t = time.gmtime(now)
    assert len(clock) == 20
    assert list(clock[:12]) == [t.tm_sec % 10, t.tm_sec // 10, t.tm_min % 10, t.tm_min // 10, t.tm_hour % 10,
                                t.tm_hour // 10, t.tm_mday % 10, t.tm_mday // 10, t.tm_mon % 10, t.tm_mon // 10,
                                6, 2]
    assert clock[12] == (t.tm_wday + 1) % 7 and clock[13:16] == bytes(3)
    assert int.from_bytes(clock[16:], "little") == int(now)


class Core:
    def __init__(self, srm=8, rtc=20):
        self.mem = {0: bytearray(srm), 1: bytearray(rtc)}

    def memory(self, kind):
        return bytes(self.mem.get(kind, b""))

    def set_memory(self, kind, data):
        m = self.mem.get(kind)
        if not m:
            return 0
        n = min(len(m), len(data))
        m[:n] = data[:n]
        return n


def machine(header_type):
    m = Machine.__new__(Machine)
    m.platform, m.core = "sfc", Core()
    m.rom = lambda address, size: bytes([header_type]) if address == 0xC0FFD6 else b""
    return m


def test_a_clock_is_set_only_for_an_spc7110_cartridge_with_none_kept():
    m = machine(0xF9)
    assert m.restore_saves({}, now=1_800_000_000) == {"rtc": 20}
    assert m.core.mem[1] == bytearray(spc7110_clock(1_800_000_000))
    m = machine(0xF9)
    assert m.restore_saves({"rtc": bytes(range(20)), "srm": b"\x01\x02"}) == {"srm": 2, "rtc": 20}
    assert bytes(m.core.mem[1]) == bytes(range(20)) and bytes(m.core.mem[0][:2]) == b"\x01\x02"
    m = machine(0x02)                                               # a cartridge with no such clock
    assert m.restore_saves({}) == {} and not any(m.core.mem[1])


class SavingMachine(FakeMachine):
    def __init__(self, *a):
        super().__init__(*a)
        self.kept, self.given = {"srm": b"\x07" * 4}, None

    def saves(self):
        return self.kept

    def restore_saves(self, kept, now=None):
        self.given = kept
        return {k: len(v) for k, v in kept.items()}


def test_the_session_writes_saves_on_close_and_puts_them_back_on_the_next_load(tmp_path):
    for name in ("games/sfc", "cores", "inbox", "scratch"):
        (tmp_path / name).mkdir(parents=True)
    (tmp_path / "games/sfc/Made Up (Japan).sfc").write_bytes(b"not a game")
    (tmp_path / "cores/fake_libretro.so").write_bytes(b"not a core")
    roots = Roots(tmp_path / "games", tmp_path / "cores", tmp_path / "inbox", tmp_path / "scratch")
    made = []
    s = Session(roots, lambda *a: made.append(SavingMachine(*a)) or made[-1])
    s.load("sfc/Made Up (Japan).sfc", "fake_libretro.so", "sfc")
    assert made[-1].given == {}
    s.close()
    kept = tmp_path / "scratch/saves/fake/sfc__Made Up (Japan).sfc.srm"
    assert kept.read_bytes() == b"\x07" * 4
    s = Session(roots, lambda *a: made.append(SavingMachine(*a)) or made[-1])
    out = s.load("sfc/Made Up (Japan).sfc", "fake_libretro.so", "sfc")
    assert made[-1].given == {"srm": b"\x07" * 4}
    s.close()
