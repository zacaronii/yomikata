"""said with when: layout: a snap at each layout the script reports, not at each saying (a close takes none)."""

import pytest

from yomikata.harness import session as harness
from yomikata.harness.session import HarnessError

from test_harness import needs_reader, session  # noqa: F401  (the made-up machine's fixture)

# The line changes every 10 frames (at 1, 10, 20, …); the script says it at once, reports its layout 3 frames on
# (the pen standing), and closes the layout 3 frames after that.
LATE = """-- reader: title つくりもの (Made Up)
-- reader: no hooks
local since
reader.on_state_loaded(function() reader.forget(); since = nil end)
reader.on_frame(function()
    local bytes = mem.cstr(mem.u32be(0x80000040), 32)
    if reader.changed("line", bytes) then
        reader.emit{ text = text.sjis(bytes), window = "w" }
        since = 0
    elseif since then
        since = since + 1
        if since == 3 then
            reader.layout("w", { space = { 64, 48 }, glyphs = { { 8, 16, 8, 8 }, { 16, 16, 8, 8 } } })
        elseif since == 6 then
            reader.layout("w", nil)
            since = nil
        end
    end
end)
"""


@needs_reader
def test_a_layout_snap_is_taken_at_the_layout_not_the_saying(session):
    session.script_try(LATE)
    session.run(1)                                                      # the first line, said at once
    out = session.steps([{"wait": 25}], said={"when": "layout", "after": 0}, prefix="ly")
    assert [s["frame"] for s in out["said"]] == [4, 13, 23]          # said at 1, 10, 20: boxed 3 frames on
    text = session.steps([{"wait": 25}], said={"after": 0}, prefix="lt")
    assert [s["frame"] for s in text["said"]] == [30, 40, 50]           # the default stays: at each saying


@needs_reader
def test_a_closed_layout_takes_no_snap(session):
    session.script_try(LATE)
    session.run(1)
    out = session.steps([{"wait": 8}], said={"when": "layout", "after": 1}, prefix="lc")
    assert out["said"] == [{"snap": "lc-said-00", "frame": 5}]           # opened at 4; the close at 7 took none


@needs_reader
def test_layout_snaps_count_against_the_cap(session, monkeypatch):
    monkeypatch.setattr(harness, "MAX_STEPS", 2)
    session.script_try(LATE)
    session.run(1)
    out = session.steps([{"wait": 45}], said={"when": "layout", "after": 0}, prefix="lm")
    assert [s["snap"] for s in out["said"]] == ["lm-said-00", "lm-said-01"]


@needs_reader
def test_layout_snaps_refuse_before_and_an_unknown_when(session):
    session.script_try(LATE)
    for bad in ({"when": "layout", "before": [4]}, {"when": "page"}, {"when": "layout", "late": 1}):
        with pytest.raises(HarnessError):
            session.steps([{"wait": 1}], said=bad, prefix="lb")
    with pytest.raises(HarnessError):
        session.replay("never-saved", said={"when": "page"})


@needs_reader
def test_when_text_is_the_saying_as_before(session):
    session.script_try(LATE)
    session.run(1)
    out = session.steps([{"wait": 15}], said={"when": "text", "after": 0}, prefix="lw")
    assert out["said"] == [{"snap": "lw-said-00", "frame": 10}]
