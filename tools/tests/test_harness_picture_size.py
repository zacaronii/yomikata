"""A script loaded right after power-on, before the core has drawn a frame, is told the picture's size
(reader.picture) at the first frame drawn; one loaded where there is a picture is told at once."""

import numpy as np
import pytest

from test_harness import FakeMachine, needs_reader

from yomikata.harness.session import Roots, Session

SIZES = """-- reader: title つくりもの (Made Up)
-- reader: no hooks
local w, h = reader.picture()
reader.log("at load " .. tostring(w) .. "x" .. tostring(h))
reader.on_frame(function()
    local fw, fh = reader.picture()
    reader.log("frame " .. tostring(fw) .. "x" .. tostring(fh))
end)
"""


class BlankAtPowerOn(FakeMachine):
    """No picture until the core has run a frame, as a libretro core right after power-on."""

    def picture(self):
        return None if self.frames == 0 else np.zeros((48, 64, 3), dtype=np.uint8)


def session_with(tmp_path, machine):
    for name in ("games/ngc", "cores", "inbox", "scratch"):
        (tmp_path / name).mkdir(parents=True)
    (tmp_path / "games/ngc/Made Up (Japan).iso").write_bytes(b"not a game")
    (tmp_path / "cores/fake_libretro.so").write_bytes(b"not a core")
    s = Session(Roots(tmp_path / "games", tmp_path / "cores", tmp_path / "inbox", tmp_path / "scratch"), machine)
    s.load("ngc/Made Up (Japan).iso", "fake_libretro.so", "ngc")
    return s


def logs(events):
    return [e["message"] for e in events if e.get("kind") == "log" and not e["message"].startswith("script ")]


@needs_reader
def test_a_script_loaded_before_the_first_frame_learns_the_size_when_one_is_drawn(tmp_path):
    s = session_with(tmp_path, BlankAtPowerOn)
    try:
        assert s.machine.frames == 0
        tried = s.script_try(SIZES)
        assert tried["loaded"]
        assert logs(tried["events"]) == ["at load nilxnil"]
        ran = s.run(2)
        assert logs(ran["events"]) == ["frame 64x48", "frame 64x48"]
    finally:
        s.close()


@needs_reader
def test_a_script_loaded_where_there_is_a_picture_is_told_at_once(tmp_path):
    s = session_with(tmp_path, FakeMachine)
    try:
        tried = s.script_try(SIZES)
        assert logs(tried["events"]) == ["at load 64x48"]
        assert logs(s.run(1)["events"]) == ["frame 64x48"]
    finally:
        s.close()


@pytest.mark.parametrize("machine", [BlankAtPowerOn])
@needs_reader
def test_a_new_script_is_sized_again(tmp_path, machine):
    s = session_with(tmp_path, machine)
    try:
        s.script_try(SIZES)
        s.run(1)
        tried = s.script_try(SIZES)                 # a picture now: told at load
        assert logs(tried["events"]) == ["at load 64x48"]
    finally:
        s.close()
