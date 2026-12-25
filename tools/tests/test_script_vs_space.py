"""Vagrant Story (games/ps1/SLPS-02377.lua) with the table that ships, on made-up memory and lines: the code 0x8F,
a step with nothing drawn, is said as a full-width space, and a space at a page's ends is trimmed from the text and
its boxes alike."""
from yomikata import reader as rd
from yomikata.bundle import bundle
from test_scripts import ROOT
from test_script_vs_layout import memory, cell, A, I, U, SPACE


def run(codes):
    table = (ROOT / "games/ps1/SLPS-02377.tbl").read_bytes()
    with rd.Reader(memory(codes), platform="ps1", game_id="SLPS-02377", data={"tbl": table}) as r:
        r.load(bundle(ROOT / "games/ps1/SLPS-02377.lua"), "SLPS-02377.lua")
        r.picture(320, 240)
        events = []
        for frame in range(1, 11):
            r.frame(frame)
            events += r.take()
    return [e["text"] for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


def test_a_space_inside_is_said_as_a_space():
    said, [layout] = run([A, SPACE, I])
    assert said == ["あ\u3000い"]
    assert layout["glyphs"] == [cell(20, 38), None, cell(44, 38)]


def test_spaces_at_the_ends_are_trimmed_from_the_text_and_the_boxes():
    said, [layout] = run([SPACE, A, I, U, SPACE])
    assert said == ["あいう"]
    assert layout["glyphs"] == [cell(32, 38), cell(44, 38), cell(56, 38)]
