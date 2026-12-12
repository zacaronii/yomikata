"""The harness's exits tool, on a made-up core where one way changes the room and another fades the picture."""
import json
import struct

import numpy as np
import pytest

from test_harness import BASE, FakeMachine
from yomikata.harness.session import HarnessError, Roots, Session


class ExitsMachine(FakeMachine):
    """The cursor at 0x30 is where the player stands: past x 120 (right) the room byte at 0x50 turns 1; above y 60
    (up) the picture fades to black. Left and down lead nowhere: the picture stays a mid grey."""

    def _step(self, buttons, stick):
        super()._step(buttons, stick)
        x, y = struct.unpack_from(">hh", self.memory, 0x30)
        self.memory[0x50] = 1 if x > 120 else 0

    def picture(self):
        x, y = struct.unpack_from(">hh", self.memory, 0x30)
        return np.full((48, 64, 3), 0 if y < 60 else 128, dtype=np.uint8)


def exits_session(tmp_path):
    for name in ("games/gb", "cores", "inbox", "scratch"):
        (tmp_path / name).mkdir(parents=True)
    (tmp_path / "games/gb/Made Up (Japan).gb").write_bytes(b"\0" * 64)
    (tmp_path / "cores/fake_libretro.so").write_bytes(b"not a core")
    s = Session(Roots(tmp_path / "games", tmp_path / "cores", tmp_path / "inbox", tmp_path / "scratch"), ExitsMachine)
    s.load("gb/Made Up (Japan).gb", "fake_libretro.so", "gb")
    return s


def test_exits_finds_the_ways_out_by_the_room_and_by_a_fade_and_puts_the_game_back(tmp_path):
    s = exits_session(tmp_path)
    before, frames = s.machine.read(BASE + 0x30, 4), s.machine.frames
    kind, out, png = s.exits(room=f"{BASE + 0x50:x}", frames=60, settle=5)
    assert kind == "both" and png.startswith(b"\x89PNG")
    ways = {row["way"]: row for row in out["ways"]}
    assert ways["right"]["changed"] and ways["right"]["how"] == "room" and ways["right"]["room"] == 1
    assert ways["up"]["changed"] and ways["up"]["how"] == "fade"
    assert not ways["left"]["changed"] and not ways["down"]["changed"]
    assert s.machine.read(BASE + 0x30, 4) == before and s.machine.frames == frames      # left where it was
    # The kept state stands where the way led, and its route is the moves to it.
    s.state_load("exit-right")
    assert s.machine.read(BASE + 0x50, 1) == b"\x01"
    route = json.loads((tmp_path / "scratch/states/exit-right.route.json").read_text())
    assert any("right" in move[1] for move in route["moves"])
    assert not (tmp_path / "scratch/states/exit-left.state.gz").exists()
    s.close()


def test_exits_without_a_room_sees_only_the_picture_and_takes_the_ways_asked(tmp_path):
    s = exits_session(tmp_path)
    kind, out, png = s.exits(ways=["up", "down-right"], frames=40, settle=0, prefix="here")
    assert [(row["way"], row["changed"]) for row in out["ways"]] == [("up", True), ("down-right", False)]
    assert (tmp_path / "scratch/states/here-up.state.gz").exists()
    with pytest.raises(HarnessError, match="ways are"):
        s.exits(ways=["north"])
    s.close()
