"""A call whose arguments the tool can't take (one it needs left out, one it hasn't) is refused before it is
counted: nothing runs, nothing goes into the record, and the budget isn't spent on it."""

import json

from yomikata.harness import mcp

from test_harness import session  # noqa: F401  (the made-up machine's fixture)

GAME = "ngc/Made Up (Japan).iso"


def ask(session, name, arguments):
    answer = mcp.handle(session, {"jsonrpc": "2.0", "id": 1, "method": "tools/call",
                                  "params": {"name": name, "arguments": arguments}})["result"]
    return answer.get("isError", False), [c["text"] for c in answer["content"] if c["type"] == "text"]


def test_a_load_without_its_core_is_refused_and_not_counted(session, tmp_path):
    wrong, texts = ask(session, "load", {"game": GAME, "state": "somewhere"})
    assert wrong and len(texts) == 1
    assert "core" in texts[0] and "platform" in texts[0] and "isn't counted" in texts[0]
    assert session.calls_so_far(GAME) == 0
    assert not (tmp_path / "scratch/record/calls.jsonl").exists()


def test_an_argument_the_tool_has_not_is_refused_and_not_counted(session):
    wrong, texts = ask(session, "run", {"frames": 2, "frame": 3})
    assert wrong and "frame" in texts[0] and "isn't counted" in texts[0]
    assert session.calls_so_far(GAME) == 0
    # A call it can take is counted as before.
    wrong, texts = ask(session, "run", {"frames": 2})
    assert not wrong and json.loads(texts[-1]) == {"calls_so_far": 1}


def test_a_failure_inside_a_tool_is_still_counted(session):
    wrong, texts = ask(session, "run", {"frames": 0})                 # takes the arguments, then refuses them
    assert wrong and json.loads(texts[-1]) == {"calls_so_far": 1}
