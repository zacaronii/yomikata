"""Persona 2: Batsu (games/ps1/SLPS-02785.lua): a choice (its 0x1109 after the answers) has no layout, since the
answers are drawn after a cursor, not from the window's first column. Invented text."""

from test_script_p2_layout import NEWLINE, Run, codes

CHOICE_ARG, CHOICE_END = bytes.fromhex("0812") + bytes.fromhex("0002"), bytes.fromhex("0911")


def test_a_choice_is_said_but_has_no_layout():
    run = Run()
    run.show(codes("あい") + NEWLINE + CHOICE_ARG + codes("うえ") + NEWLINE + codes("おか") + CHOICE_END)
    assert len(run.said()) == 1
    assert run.layouts() == []


def test_a_plain_message_after_a_choice_still_has_its_layout():
    run = Run()
    run.show(codes("あい") + NEWLINE + CHOICE_ARG + codes("うえ") + CHOICE_END)
    run.show(codes("おか"))
    assert run.layouts()[-1]["box"] == [16, 170, 24, 12]
