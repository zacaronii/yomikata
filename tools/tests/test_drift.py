"""`yomikata drift`: a live call against its rehearsal. Every event field but its frame counts, and so do the said
snaps' count, why the call stopped, and events an answer left out. Invented lines."""

import json

from yomikata.cli import main
from yomikata.drift import answer, compare


def said(frame=100, speaker="アイ", ruby=None, window="dialogue"):
    return {"frames": 500, "steps": [], "said": [{"snap": "x-said-00", "frame": frame + 4}],
            "events": [{"kind": "text", "frame": frame, "seq": 1, "id": "ab", "channel": "dialogue", "speaker": speaker,
                        "text": "そらがあおい", "ruby": ruby or [], "window": window},
                       {"kind": "layout", "frame": frame, "seq": 1, "window": window, "space": [320, 240],
                        "box": [16, 200, 96, 16], "glyphs": [[16 + 16 * n, 200, 16, 16] for n in range(6)]}]}


def rpc(path, *answers, tail=None):
    lines = []
    for n, one in enumerate(answers, 1):
        content = [{"type": "text", "text": json.dumps(one, ensure_ascii=False)}, {"type": "image", "data": ""}]
        content.append({"type": "text", "text": json.dumps({"calls_so_far": n, **(tail or {})})})
        lines.append(json.dumps({"jsonrpc": "2.0", "id": 10 + n, "result": {"content": content}}, ensure_ascii=False))
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return path


def test_the_same_call_a_few_frames_apart_is_the_same():
    result = compare(said(100), said(102))
    assert result["same"] and result["frame drift"] == 2 and result["reasons"] == []


def test_a_speaker_ruby_window_or_said_count_that_differs_is_drift():
    rehearsed = said(ruby=[[0, 2, "そら"]], speaker="カイ", window="message")
    rehearsed["said"].append({"snap": "x-said-01", "frame": 300})
    result = compare(said(), rehearsed)
    assert not result["same"]
    assert result["reasons"] == ["event 0 (text): ruby, speaker, window", "event 1 (layout): window",
                                 "said snaps: 1 live, 2 rehearsed"]
    assert all("そら" not in r for r in result["reasons"])          # names and numbers, never the text


def test_a_box_an_event_more_or_a_stop_that_differs_is_drift():
    moved = said()
    moved["events"][1]["glyphs"][2] = [50, 205, 16, 16]
    assert compare(said(), moved)["reasons"] == ["event 1 (layout): glyphs"]
    more = said()
    more["events"].append({"kind": "layout", "frame": 200, "window": "dialogue", "closed": True})
    assert compare(said(), more)["reasons"] == ["events: 2 live, 3 rehearsed"]
    stopped = {**said(), "stopped": "time", "left": 2}
    assert compare(stopped, said())["reasons"] == ["stopped: 'time' live, None rehearsed",
                                                   "left: 2 live, None rehearsed"]


def test_an_answer_that_left_events_out_never_passes(tmp_path):
    live = answer(rpc(tmp_path / "out.jsonl", said(), tail={"events_left_out": 4}))
    assert live["events_left_out"] == 4
    result = compare(live, said())
    assert not result["same"] and result["reasons"] == ["live left out 4 events: split the call"]


def test_answers_are_read_by_their_call_and_the_command_says_so(tmp_path, capsys):
    live = rpc(tmp_path / "out.jsonl", said(frame=10), said(frame=100, speaker="カイ"))
    rehearsed = rpc(tmp_path / "a1.out", said(frame=12))
    assert answer(live, 11)["events"][0]["frame"] == 10 and answer(live)["events"][0]["speaker"] == "カイ"
    assert main(["drift", str(live), str(rehearsed), "--live-id", "11"]) == 0
    assert json.loads(capsys.readouterr().out)["same"]
    assert main(["drift", str(live), str(rehearsed)]) == 1
    plain = tmp_path / "a2.json"
    plain.write_text(json.dumps(said(frame=12)), encoding="utf-8")
    assert main(["drift", str(live), str(plain), "--live-id", "11"]) == 0
