"""A call's answer holds at most MAX_EVENTS events. When the script gave more, the answer says how many it left
out, so that two answers that differ only past the cap don't look the same. Made-up lines."""

import json

from yomikata.harness import mcp
from yomikata.harness import session as harness

from test_harness import SCRIPT, needs_reader, session  # noqa: F401  (the made-up machine's fixture)


def ask(session, name, arguments):
    answer = mcp.handle(session, {"jsonrpc": "2.0", "id": 1, "method": "tools/call",
                                  "params": {"name": name, "arguments": arguments}})["result"]
    return [json.loads(c["text"]) for c in answer["content"] if c["type"] == "text"]


@needs_reader
def test_events_past_the_cap_are_counted_in_the_answer(session, monkeypatch):
    session.script_try(SCRIPT)
    session.run(1)
    monkeypatch.setattr(harness, "MAX_EVENTS", 3)
    out, *_, count = ask(session, "steps", {"steps": [{"wait": 45}], "said": {"after": 0}})
    assert len(out["said"]) == 4 and len(out["events"]) == 3              # 8 events came, 3 kept
    assert count["events_left_out"] == 5


@needs_reader
def test_a_call_within_the_cap_says_nothing_of_it(session):
    session.script_try(SCRIPT)
    session.run(1)
    *_, count = ask(session, "steps", {"steps": [{"wait": 45}]})
    assert "events_left_out" not in count
    *_, count = ask(session, "run", {"frames": 2})
    assert "events_left_out" not in count
