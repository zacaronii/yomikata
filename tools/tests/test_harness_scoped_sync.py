"""The harness puts on the disk only what it wrote, never the whole machine: os.sync() took minutes on a busy
server."""
import os
import time

import pytest

from yomikata.harness import mcp


def make(path, text, age=0):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")
    if age:
        old = time.time() - age
        os.utime(path, (old, old))
    return path


def test_only_the_files_changed_since_the_start_are_written(tmp_path):
    start = time.time() - 1
    new_record = make(tmp_path / "record/calls.jsonl", "{}\n")
    new_snap = make(tmp_path / "snaps/a-000.json", "{}")
    make(tmp_path / "snaps/old-000.json", "{}", age=3600)
    make(tmp_path / "states/old.state.gz", "x", age=3600)
    assert sorted(mcp.written(tmp_path, start)) == sorted([new_record, new_snap])


def test_the_sync_fsyncs_those_files_and_their_folders_and_never_the_machine(tmp_path, monkeypatch):
    start = time.time() - 1
    record = make(tmp_path / "record/calls.jsonl", "{}\n")
    snap = make(tmp_path / "snaps/a-000.json", "{}")
    make(tmp_path / "snaps/old-000.json", "{}", age=3600)
    synced = []
    monkeypatch.setattr(mcp, "_fsync", synced.append)
    monkeypatch.setattr(os, "sync", lambda: pytest.fail("the whole machine was synced"))
    mcp._sync(tmp_path, start)
    assert sorted(synced) == sorted([record, snap, record.parent, snap.parent])


def test_without_a_scratch_nothing_is_synced(monkeypatch):
    monkeypatch.setattr(os, "sync", lambda: pytest.fail("the whole machine was synced"))
    monkeypatch.setattr(mcp, "_fsync", lambda path: pytest.fail(f"{path} was synced"))
    mcp._sync()


def test_a_file_that_cant_be_opened_is_passed_over(tmp_path):
    mcp._fsync(tmp_path / "gone.json")              # no error: it went between the walk and the sync
    made = make(tmp_path / "here.json", "{}")
    mcp._fsync(made)
    mcp._fsync(tmp_path)


def test_finish_syncs_what_the_session_wrote(tmp_path, monkeypatch):
    class Roots:
        scratch = tmp_path

    class Session:
        roots, started = Roots(), time.time() - 1

        def close(self):
            make(tmp_path / "saves/game.srm", "save")

    synced = []
    monkeypatch.setattr(mcp, "_fsync", synced.append)
    monkeypatch.setattr(os, "sync", lambda: pytest.fail("the whole machine was synced"))
    assert mcp.finish(Session(), leave=lambda code: pytest.fail("left"), wait=5)
    assert tmp_path / "saves/game.srm" in synced and tmp_path / "saves" in synced
