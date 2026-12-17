"""The shared state store: a state kept for one game or core isn't given to another's, and a name another game's
state holds isn't taken."""

import hashlib

import pytest

from test_harness import FakeMachine

from yomikata.harness.session import HarnessError, Roots, Session

GAME, OTHER = "ngc/Made Up (Japan).iso", "ngc/Other One (Japan).iso"


@pytest.fixture
def roots(tmp_path):
    for name in ("games/ngc", "cores", "inbox", "scratch"):
        (tmp_path / name).mkdir(parents=True)
    for game in (GAME, OTHER):
        (tmp_path / "games" / game).write_bytes(b"not a game")
    (tmp_path / "cores/fake_libretro.so").write_bytes(b"not a core")
    (tmp_path / "cores/twin_libretro.so").write_bytes(b"another core")
    return Roots(tmp_path / "games", tmp_path / "cores", tmp_path / "inbox", tmp_path / "scratch")


def saved(roots, name, game=GAME, core="fake_libretro.so"):
    s = Session(roots, FakeMachine)
    s.load(game, core, "ngc")
    s.run(5)
    s.state_save(name)
    s.close()


def test_another_game_s_state_is_refused_before_the_core_gets_it(roots):
    saved(roots, "tp-a", game=OTHER)
    s = Session(roots, FakeMachine)
    with pytest.raises(HarnessError, match="is a state of ngc/Other One"):
        s.load(GAME, "fake_libretro.so", "ngc", state="tp-a")
    s.load(GAME, "fake_libretro.so", "ngc")
    with pytest.raises(HarnessError, match="another game's state"):
        s.state_load("tp-a")
    s.close()


def test_a_state_of_another_core_here_is_refused_and_one_of_an_older_build_is_tried(roots):
    saved(roots, "kept", core="twin_libretro.so")
    s = Session(roots, FakeMachine)
    with pytest.raises(HarnessError, match="saved with twin_libretro.so"):
        s.load(GAME, "fake_libretro.so", "ngc", state="kept")
    way = roots.scratch / "states/kept.route.json"
    way.write_text(way.read_text().replace(hashlib.sha256(b"another core").hexdigest(), "0" * 64))
    assert s.load(GAME, "fake_libretro.so", "ngc", state="kept", settle=0)["frames"] == 5
    s.close()


def test_the_same_game_and_core_load_as_before(roots):
    saved(roots, "kept")
    s = Session(roots, FakeMachine)
    assert s.load(GAME, "fake_libretro.so", "ngc", state="kept", settle=0)["frames"] == 5
    assert s.state_load("kept")["loaded"] == "kept"
    s.close()


def test_a_name_another_game_s_state_holds_is_not_taken(roots):
    saved(roots, "tp-a", game=OTHER)
    s = Session(roots, FakeMachine)
    s.load(GAME, "fake_libretro.so", "ngc")
    with pytest.raises(HarnessError, match="already a state of ngc/Other One"):
        s.state_save("tp-a")
    assert s.state_save("mine")["state"] == "mine"
    assert s.state_save("mine")["state"] == "mine"                  # its own game's state saved over, as before
    s.close()
