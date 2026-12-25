"""Whether a live harness call gave what its rehearsal gave (`yomikata drift`).

A rehearsal runs a call offline before it is run live; the two answers are then held side by side. Every event
field counts but its frame and its numbers (`frame`, `seq`, `id`, also in a layout's `earlier` texts): a speaker,
ruby, window or space that differs is drift as much as a text or a box. So do the said snaps' count and why the call stopped (`stopped`, `left`).
An answer that left events out (`events_left_out`, past the cap) can't be held against anything: it fails, and
the call is to be split. What is printed is names and numbers, never the game's text.
"""

from __future__ import annotations

import json
from pathlib import Path

IGNORED = ("frame", "seq", "id")


def answer(path: Path, call: int | None = None) -> dict:
    """A harness answer: from a file of JSON-RPC lines (the harness's output, or a rehearsal's raw answer), the
    one whose `id` is `call` (the last when None), or a file holding the answer's JSON alone. The count line the
    harness ends an answer with gives its `events_left_out`."""
    text = Path(path).read_text(encoding="utf-8")
    try:
        whole = json.loads(text)
    except json.JSONDecodeError:
        whole = None
    if isinstance(whole, dict) and "result" not in whole:
        return whole
    found = whole if isinstance(whole, dict) else None
    if found is not None and call is not None and found.get("id") != call:
        found = None
    if found is None:
        for line in text.splitlines():
            if not line.strip():
                continue
            row = json.loads(line)
            if "result" in row and (call is None or row.get("id") == call):
                found = row
    if found is None:
        raise ValueError(f"no answer{'' if call is None else f' with id {call}'} in {path}")
    texts = [c["text"] for c in found["result"].get("content", []) if c.get("type") == "text"]
    if not texts:
        raise ValueError(f"the answer in {path} has no text")
    out = json.loads(texts[0])
    if not isinstance(out, dict):
        raise ValueError(f"the answer in {path} isn't an object")
    for extra in texts[1:]:
        try:
            tail = json.loads(extra)
        except json.JSONDecodeError:
            continue
        if isinstance(tail, dict) and "events_left_out" in tail:
            out["events_left_out"] = tail["events_left_out"]
    return out


def _bare(v):
    """`v` without the frames and numbers, at any depth: a layout's `earlier` texts carry their own `seq` and `id`."""
    if isinstance(v, dict):
        return {k: _bare(x) for k, x in v.items() if k not in IGNORED}
    if isinstance(v, list):
        return [_bare(x) for x in v]
    return v


def _event(e: dict) -> str:
    return json.dumps(_bare(e), sort_keys=True, ensure_ascii=False)


def compare(live: dict, rehearsal: dict) -> dict:
    """What differs between two answers to the same call: `same` true when nothing does, else the reasons, as
    names and numbers (an event's place and the fields that differ). `frame drift` is the most the events'
    frames differ by, which is allowed."""
    reasons = []
    a, b = live.get("events", []), rehearsal.get("events", [])
    if len(a) != len(b):
        reasons.append(f"events: {len(a)} live, {len(b)} rehearsed")
    for n, (x, y) in enumerate(zip(a, b)):
        if _event(x) != _event(y):
            fields = sorted(k for k in set(x) | set(y) if k not in IGNORED and _bare(x.get(k)) != _bare(y.get(k)))
            reasons.append(f"event {n} ({x.get('kind')}): {', '.join(fields)}")
    for key in ("stopped", "left"):
        if live.get(key) != rehearsal.get(key):
            reasons.append(f"{key}: {live.get(key)!r} live, {rehearsal.get(key)!r} rehearsed")
    said = len(live.get("said", [])), len(rehearsal.get("said", []))
    if said[0] != said[1]:
        reasons.append(f"said snaps: {said[0]} live, {said[1]} rehearsed")
    for side, one in (("live", live), ("rehearsed", rehearsal)):
        if one.get("events_left_out"):
            reasons.append(f"{side} left out {one['events_left_out']} events: split the call")
    drift = max([abs((x.get("frame") or 0) - (y.get("frame") or 0)) for x, y in zip(a, b)] or [0])
    return {"same": not reasons, "events": [len(a), len(b)], "said": list(said), "frame drift": drift,
            "frames": [live.get("frames"), rehearsal.get("frames")], "reasons": reasons}
