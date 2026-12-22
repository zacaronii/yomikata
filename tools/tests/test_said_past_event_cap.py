"""said snaps go on past the events a call keeps for its answer (MAX_EVENTS): a page said over and over fills
them, and the snaps after it must still come (Devil Survivor 2's replay lost every layout past that point)."""

from yomikata.harness import session as harness

from test_harness import SCRIPT, needs_reader, session  # noqa: F401  (the made-up machine's fixture)


@needs_reader
def test_said_snaps_go_on_once_the_answers_events_are_full(session, monkeypatch):
    monkeypatch.setattr(harness, "MAX_EVENTS", 3)
    session.script_try(SCRIPT)
    session.run(1)
    out = session.steps([{"wait": 45}], said={"after": 0}, prefix="cap")
    assert len(out["events"]) <= 3
    assert [s["frame"] for s in out["said"]] == [10, 20, 30, 40]


@needs_reader
def test_layout_snaps_go_on_once_the_answers_events_are_full(session, monkeypatch):
    monkeypatch.setattr(harness, "MAX_EVENTS", 3)
    session.script_try(SCRIPT)
    session.run(1)
    out = session.steps([{"wait": 45}], said={"when": "layout", "after": 0}, prefix="cal")
    assert [s["frame"] for s in out["said"]] == [10, 20, 30, 40]
    assert session.said_feed is None                                 # put away with the hook
