"""A steps call's until event and on go on past the events a call keeps for its answer (MAX_EVENTS): once a long
call has filled them, a later step must still see what the script says."""

from yomikata.harness import session as harness

from test_harness import SCRIPT, needs_reader, session  # noqa: F401  (the made-up machine's fixture)


@needs_reader
def test_until_event_sees_a_saying_once_the_answers_events_are_full(session, monkeypatch):
    monkeypatch.setattr(harness, "MAX_EVENTS", 3)
    session.script_try(SCRIPT)
    session.run(1)
    out = session.steps([{"wait": 25}, {"until": {"event": "text", "limit": 20}}], prefix="cue")
    assert len(out["events"]) <= 3
    assert out["steps"][1]["stopped"] == "event"
    assert "stopped" not in out
    assert session.step_feed is None                                 # put away with the call


@needs_reader
def test_on_answers_a_saying_once_the_answers_events_are_full(session, monkeypatch):
    monkeypatch.setattr(harness, "MAX_EVENTS", 3)
    session.script_try(SCRIPT)
    session.run(1)
    out = session.steps([{"wait": 25}, {"wait": 10}], on={"text": [{"wait": 1}]}, prefix="cuo")
    assert [row["step"] for row in out["steps"] if row.get("on")] == [0, 1]
