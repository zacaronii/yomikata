"""Moonlight Syndrome (games/ps1/SLPS-01001.lua): a text's characters fade in, the last one's colour (+4 of its
sprite) climbing to 0x80; its boxes come once that one is whole, not as it is said. Invented text."""

from test_script_ms_layout import OLD, Run, row


def test_the_boxes_wait_for_the_last_character_to_fade_in():
    run = Run()
    spots = OLD + row(160, 32, 45, 57, 71)
    run.show("きょうは", spots, colour=0x08)
    assert run.said() == ["きょうは"] and run.layouts() == []
    run.show("きょうは", spots, colour=0x40)
    assert run.layouts() == []
    run.show("きょうは", spots)
    [layout] = run.layouts()
    assert layout["glyphs"] == [[32, 160, 13, 16], [45, 160, 12, 16], [57, 160, 14, 16], [71, 160, 14, 16]]


def test_a_page_going_on_waits_again_for_its_new_part():
    run = Run()
    first = OLD + row(160, 32, 45, 57, 71)
    run.show("きょうは", first)
    run.show("きょうは\nあめ", first + row(176, 32, 46), colour=0x10)
    assert run.said() == ["きょうは", "あめ"] and len(run.layouts()) == 1
    run.show("きょうは\nあめ", first + row(176, 32, 46))
    assert run.layouts()[-1]["glyphs"] == [[32, 176, 14, 16], [46, 176, 14, 16]]
