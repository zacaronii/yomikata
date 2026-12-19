"""Gyakuten Saiban and Gyakuten Saiban 2 (games/gba/AGB-ASBJ.lua, AGB-A3GJ.lua): a row's end the script holds ahead of
a page's first character starts no row on screen, so the page's boxes are where its sprites are. Each game's own
layout tests' invented game and run, with such a page."""
import importlib.util
from pathlib import Path

import pytest

HERE = Path(__file__).resolve().parent


def suite(name):
    spec = importlib.util.spec_from_file_location(f"_{name}", HERE / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@pytest.mark.parametrize("name", ["test_script_gyakuten_layout", "test_script_gyakuten2_layout"])
def test_a_row_end_before_a_pages_first_character_starts_no_row(name):
    t = suite(name)
    words = (t.A, t.WAIT, t.ROW, t.SPACE, t.A, t.I, t.ROW, t.A, t.SPACE, t.I, t.WAIT)
    game = t.Game(words)
    game.at = t.BASE + 2 * (len(words) - 1)
    _, run = t.standing(game)
    assert run.said()[-1] == t.PAGE
    (lay,) = run.layouts()
    assert lay["glyphs"] == [b if b else None for b in t.BOXES]
