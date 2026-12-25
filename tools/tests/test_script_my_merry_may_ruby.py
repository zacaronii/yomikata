"""My Merry May (games/psp/ULJM05603.lua) on made-up memory and lines: a sentence's furigana count from the first
character shown, also when the sentence begins with a row break (%N), as every one after the first does."""
from test_script_my_merry_may import ROOT, memory, typing, rd, bundle


def events(page, length):
    moments = [memory("", 0, 0)] * 3 + [memory(page, length, 0)] * 2 + typing(page, 0, length)
    with rd.Reader(moments[0], platform="psp", game_id="ULJM05603") as r:
        r.load(bundle(ROOT / "games/psp/ULJM05603.lua"), "ULJM05603.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += r.take("text")
    return said


def test_ruby_at_the_start():
    [e] = events("{漢字}[かんじ]だ。%K%P", 5)
    assert e["text"] == "漢字だ。" and e["ruby"] == [[0, 2, "かんじ"]]


def test_ruby_after_a_leading_row_break():
    [e] = events("%N{漢字}[かんじ]だ。%K%P", 5)
    assert e["text"] == "漢字だ。" and e["ruby"] == [[0, 2, "かんじ"]], e["ruby"]


def test_ruby_after_a_leading_row_break_and_a_word():
    [e] = events("%Nあの{漢字}[かんじ]。%K%P", 6)
    assert e["text"] == "あの漢字。" and e["ruby"] == [[2, 2, "かんじ"]], e["ruby"]
