"""replay gives at most MAX_ROWS events; when there were more it says so, with how many and how many sayings."""

from yomikata.harness import session as harness

from test_harness import SCRIPT, needs_reader, session  # noqa: F401  (the made-up machine's fixture)


def _three_lines(session):
    machine, plain = session.machine, session.machine._step
    lines = ["いち", "にい", "さん"]

    def game(buttons, stick):
        m = machine.memory
        plain(buttons, stick)
        if "a" in buttons and m[0x7F3] == 0:
            m[0x7F2] += 1
        m[0x7F3] = 1 if "a" in buttons else 0
        line = lines[m[0x7F2] - 1].encode("cp932") if m[0x7F2] else b""
        m[0x100:0x120] = line + bytes(0x20 - len(line))
    machine._step = game
    machine.memory[0x7F2] = machine.memory[0x7F3] = 0
    machine.memory[0x100:0x120] = bytes(0x20)
    session.state_save("rc-a")
    session.steps([{"buttons": ["a"], "hold": 4, "wait": 40} for _ in range(3)])
    session.state_save("rc-b")
    session.state_load("rc-a")
    assert session.script_try(SCRIPT, "GXXJ01.lua")["loaded"]


@needs_reader
def test_a_replay_with_more_events_than_it_gives_says_how_many(session, monkeypatch):
    _three_lines(session)
    monkeypatch.setattr(harness, "MAX_ROWS", 2)
    out = session.replay("rc-b")
    assert len(out["events"]) == 2
    total, sayings = out["events_cut"].split(" events, the first 2 given; ")
    assert int(total) > 2 and sayings == "3 of them sayings", out


@needs_reader
def test_a_replay_with_room_for_its_events_says_nothing_of_a_cut(session):
    _three_lines(session)
    out = session.replay("rc-b")
    assert [e["text"] for e in out["events"] if e["kind"] == "text"] == ["いち", "にい", "さん"]
    assert "events_cut" not in out
