"""A step with `reset`: the console's reset button, kept in the way to here and pressed again by a waypoint."""

import pytest

from test_harness import FakeMachine
from yomikata.harness.session import HarnessError, Roots, Session


class ResettingMachine(FakeMachine):
    def __init__(self, *a):
        super().__init__(*a)
        self.resets = 0

    def reset(self):
        self.resets += 1


def roots(tmp_path):
    for name in ("games/sfc", "cores", "inbox", "scratch"):
        (tmp_path / name).mkdir(parents=True, exist_ok=True)
    (tmp_path / "games/sfc/Made Up (Japan).sfc").write_bytes(b"not a game")
    (tmp_path / "cores/fake_libretro.so").write_bytes(b"not a core")
    return Roots(tmp_path / "games", tmp_path / "cores", tmp_path / "inbox", tmp_path / "scratch")


def test_reset_is_kept_in_the_way_and_a_waypoint_presses_it_again(tmp_path):
    made = []

    def make(*a):
        made.append(ResettingMachine(*a))
        return made[-1]
    s = Session(roots(tmp_path), make)
    s.load("sfc/Made Up (Japan).sfc", "fake_libretro.so", "sfc")
    s.steps([{"wait": 10}, {"reset": True, "wait": 5}])
    assert made[-1].resets == 1 and made[-1].frames == 15
    assert {"reset": True} in s.route["moves"]
    s.state_save("after-reset", waypoint=True)
    s.close()

    s = Session(roots(tmp_path), make)
    s.state_load("after-reset", waypoint=True, replay=True)        # its moves played again from power-on
    assert made[-1].resets == 1 and made[-1].frames == 15
    s.close()


def test_a_core_without_reset_refuses_it(tmp_path):
    s = Session(roots(tmp_path), lambda *a: FakeMachine(*a))
    s.load("sfc/Made Up (Japan).sfc", "fake_libretro.so", "sfc")
    with pytest.raises(HarnessError, match="no reset"):
        s.steps([{"reset": True}])
    s.close()
