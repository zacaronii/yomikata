"""yomikata drift: a layout's `earlier` texts carry their own `seq` and `id`, taken aside as the event's own are; a
file holding one JSON-RPC line is read by the call asked for like a file of many."""
import json

import pytest

from yomikata.drift import answer, compare


def said(first_seq, frame=100, second="えおか"):
    """Two texts in one window, the second's layout naming the first as an earlier one still shown; the reader had
    emitted first_seq - 1 texts before the call."""
    one, two = first_seq, first_seq + 1
    boxes = [[16 + 8 * n, 200, 8, 16] for n in range(3)]
    return {"frames": 500, "events": [
        {"kind": "text", "frame": frame, "seq": one, "id": "aa", "channel": "dialogue", "text": "あいう",
         "window": "message"},
        {"kind": "layout", "frame": frame, "seq": one, "window": "message", "space": [256, 224], "glyphs": boxes},
        {"kind": "text", "frame": frame + 30, "seq": two, "id": "bb", "channel": "dialogue", "text": second,
         "window": "message"},
        {"kind": "layout", "frame": frame + 30, "seq": two, "window": "message", "space": [256, 224],
         "glyphs": [[x, y + 16, w, h] for x, y, w, h in boxes],
         "earlier": [{"seq": one, "id": "aa", "glyphs": boxes}]}]}


def test_the_same_call_with_the_readers_count_elsewhere_is_the_same():
    result = compare(said(41), said(1, frame=103))
    assert result["same"], result["reasons"]


def test_an_earlier_text_whose_boxes_differ_is_still_drift():
    live, rehearsed = said(41), said(1)
    rehearsed["events"][3]["earlier"][0]["glyphs"] = [[0, 0, 8, 16]]
    result = compare(live, rehearsed)
    assert not result["same"] and result["reasons"] == ["event 3 (layout): earlier"]


def test_a_text_that_differs_names_only_its_text():
    result = compare(said(41), said(1, second="えおき"))
    assert result["reasons"] == ["event 2 (text): text"]


def test_a_file_of_one_line_is_read_by_its_call(tmp_path):
    line = {"jsonrpc": "2.0", "id": 11, "result": {"content": [{"type": "text", "text": json.dumps(said(1))}]}}
    one = tmp_path / "one.out"
    one.write_text(json.dumps(line) + "\n", encoding="utf-8")
    assert answer(one, 11)["frames"] == 500
    assert answer(one)["frames"] == 500
    with pytest.raises(ValueError):
        answer(one, 99)
