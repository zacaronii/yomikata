"""Tokimeki Memorial 4 (games/psp/NPJH50127.lua): holding L hides the window (0x09199E24 goes 0) and the log screen
takes it away (0x09199DFC goes 1) while its page still reads typed. The layout closes while either holds, and comes
back eight frames after both clear, the window having faded in. Invented text."""

import struct

from test_script_tm4_layout import Run, cells, memory

WINDOW_UP, LOG_SCREEN = 0x09199E24, 0x09199DFC


class FlagRun(Run):
    def show(self, frames=10, window=1, log=0, **kwargs):
        under = memory(**kwargs)
        flags = {WINDOW_UP: bytes([window]), LOG_SCREEN: bytes([log])}

        def read(address, size):
            for at, data in flags.items():
                if at <= address < at + len(data):
                    return data[address - at:address - at + size]
            return under(address, size)
        self.reader.read = read
        for _ in range(frames):
            self.frame += 1
            self.reader.frame(self.frame)
            self.events += [(kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]


def test_holding_l_closes_the_layout_and_it_comes_back_once_the_window_has_faded_in():
    run = FlagRun()
    drawn, _ = cells(["だれか「あいう」"])
    run.show(page="あいう", lists=drawn)
    run.show(frames=5, page="あいう", lists=drawn, window=0)
    assert [lay is None for lay in run.layouts()] == [False, True]
    run.show(frames=7, page="あいう", lists=drawn)
    assert [lay is None for lay in run.layouts()] == [False, True]
    run.show(frames=1, page="あいう", lists=drawn)
    assert [lay is None for lay in run.layouts()] == [False, True, False]
    assert run.said() == ["だれか「あいう」"]


def test_the_log_screen_closes_the_layout_while_it_is_up():
    run = FlagRun()
    drawn, _ = cells(["だれか「かきく」"])
    run.show(page="かきく", lists=drawn)
    run.show(frames=30, page="かきく", lists=drawn, log=1)
    assert [lay is None for lay in run.layouts()] == [False, True]


def test_a_page_said_while_hidden_waits_for_the_window():
    run = FlagRun()
    drawn, _ = cells(["だれか「さしす」"])
    run.show(page="さしす", lists=drawn, window=0)
    assert run.said() == ["だれか「さしす」"] and run.layouts() == []
    run.show(frames=8, page="さしす", lists=drawn)
    assert [lay is None for lay in run.layouts()] == [False]
