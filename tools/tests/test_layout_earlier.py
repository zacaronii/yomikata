"""A layout's `earlier`: where the texts said before the window's latest are drawn (docs/script-api.md,
`reader.layout`). Needs the library built from runtime/, as test_reader.py does."""

import os

import pytest

from yomikata import reader as rd

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

CELL = "{0, 0, 8, 8}"


def reader():
    return rd.Reader(lambda a, n: b"", platform="sfc", game_id="TEST")


def ev(r, code):
    return r.eval(code)


def say(r, text, window="w", **more):
    extra = "".join(f", {k} = '{v}'" for k, v in more.items())
    return ev(r, f"reader.emit{{text = '{text}', window = '{window}'{extra}}}")


def layout(r, earlier, glyphs=CELL):
    ev(r, f"reader.layout('w', {{glyphs = {{{glyphs}}}, earlier = {earlier}}})")
    (event,) = r.take("layout")
    return event


def test_emit_gives_the_number_the_host_gets():
    with reader() as r:
        assert say(r, "あ") == "1" and say(r, "い") == "2"
        assert [e["seq"] for e in r.take("text")] == [1, 2]
        assert ev(r, "reader.emit{text = ''}") == "nil" and r.take("text") == []


def test_earlier_texts_come_beside_the_latest_one_s_glyphs():
    with reader() as r:
        say(r, "あい", id="one")
        say(r, "う", id="two")
        say(r, "え", id="three")
        got = layout(r, "{{seq = 2, glyphs = {{0, 16, 8, 8}}}, {seq = 1, glyphs = {{0, 8, 8, 8}, false}}}")
        assert got["seq"] == 3 and got["glyphs"] == [[0, 0, 8, 8]]
        assert got["earlier"] == [{"seq": 1, "id": "one", "glyphs": [[0, 8, 8, 8], None]},
                                  {"seq": 2, "id": "two", "glyphs": [[0, 16, 8, 8]]}]


def test_a_layout_without_earlier_texts_is_as_it_was():
    with reader() as r:
        say(r, "あ")
        want = {"window": "w", "seq": 1, "space": [256, 224], "glyphs": [[0, 0, 8, 8]]}
        assert layout(r, "nil") == want and layout(r, "{}") == want


def test_the_same_words_twice_are_told_apart_by_number():
    with reader() as r:
        for text in ("あ", "あ", "い"):
            say(r, text)
        got = layout(r, "{{seq = 1, glyphs = {{0, 8, 8, 8}}}, {seq = 2, glyphs = {{0, 16, 8, 8}}}}")["earlier"]
        assert [(e["seq"], e["glyphs"]) for e in got] == [(1, [[0, 8, 8, 8]]), (2, [[0, 16, 8, 8]])]
        assert got[0]["id"] == got[1]["id"]


def test_what_is_not_an_earlier_text_showing_there_is_left_out():
    with reader() as r:
        say(r, "あい")
        say(r, "よそ", window="other")
        say(r, "う")
        one = "glyphs = {{0, 8, 8, 8}}"
        assert "earlier" not in layout(r, f"{{{{seq = 2, {one}}}, {{seq = 3, {one}}}, {{seq = 9, {one}}}}}")
        assert "earlier" not in layout(r, "{{seq = 1, glyphs = {false, {0, 0, 1/0, 8}}}}")   # no cell left
        got = layout(r, f"{{{{seq = 1, {one}}}, {{seq = 1, {one}}}}}")["earlier"]
        assert [e["glyphs"] for e in got] == [[[0, 8, 8, 8], None]]                          # once, an entry a character


def test_a_state_loaded_forgets_them():
    with reader() as r:
        say(r, "あ")
        r.state_loaded()
        say(r, "い")
        assert "earlier" not in layout(r, "{{seq = 1, glyphs = {{0, 8, 8, 8}}}}")


@pytest.mark.parametrize("earlier", ["1", "{1}", "{{glyphs = {}}}", "{{seq = 1}}", "{{seq = 1.5, glyphs = {}}}"])
def test_a_mistake_is_told(earlier):
    with reader() as r:
        say(r, "あ")
        with pytest.raises(rd.ScriptError, match="earlier"):
            layout(r, earlier)
