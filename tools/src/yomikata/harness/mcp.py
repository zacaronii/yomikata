"""The harness as an MCP server on standard input and output: one JSON-RPC message a line.

Only what a tool server needs of the protocol is here (initialize, tools/list, tools/call, ping), so that the
harness needs no network and no library beyond the tools' own."""

from __future__ import annotations

import base64
import inspect
import json
import os
import sys
import threading
import time
from pathlib import Path
from typing import IO

from .session import HarnessError, Session, aliases, tools

PROTOCOL = "2024-11-05"


def describe(session: Session) -> list[dict]:
    out = []
    for name, (description, properties, _) in tools(session).items():
        schema = {"type": "object", "properties": {k: {"type": t, "description": d} for k, (t, d, _) in properties.items()},
                  "required": [k for k, (_, _, needed) in properties.items() if needed]}
        out.append({"name": name, "description": description, "inputSchema": schema})
    return out


def call(session: Session, name: str, arguments: dict) -> dict:
    """A tool's result as MCP content. What goes wrong comes back as an error result, for the agent to read.
    Every call of a tool the harness has goes into scratch's record of calls, and its answer ends with the
    count of the game's calls so far."""
    known = tools(session, aliases=True)
    if name not in known:
        return {"content": [{"type": "text", "text": f"no such tool: {name}"}], "isError": True}
    instead = aliases().get(name)
    if instead:
        # An old name, kept for recorded scripts and the nightly check: one line each time, to know when to drop it.
        print(f"deprecated tool name: {name} (use {instead})", file=sys.stderr, flush=True)
    # A game with a budget takes no call past it (`budget` itself aside, which says the count and raises it).
    # A refused call ran nothing and isn't in the record.
    ahead = arguments.get("game") if name in ("load", "budget") and isinstance(arguments.get("game"), str) else None
    refusal = session.over_budget(ahead or session.game) if name != "budget" else None
    if refusal:
        return {"content": [{"type": "text", "text": refusal}], "isError": True}
    # Arguments the tool can't take (one it needs left out, one it hasn't) are refused before the call is
    # counted: nothing would run (the tool fails as it is called), so no call is spent on them.
    wrong = _wrong_arguments(known[name], arguments)
    if wrong:
        return {"content": [{"type": "text", "text": wrong}], "isError": True}
    session.begin_call(name, arguments, ahead)
    began = time.monotonic()
    answer = _call(known[name][2], arguments)
    session.record_call(name, arguments, not answer.get("isError"), time.monotonic() - began, _outcome(name, answer),
                        game=ahead)
    game = session.game or ahead
    count = {}
    if game:
        # The count after this call, from the record: so that it is before the eyes at every step.
        limit, used = session.budget_of(game), session.calls_so_far(game)
        count = {"calls_so_far": used, **({"budget": limit, "left": max(0, limit - used)} if limit is not None else {})}
    if getattr(session, "events_left_out", 0):
        # The script gave more than the answer's events hold: what came after the last one shown isn't in it.
        count["events_left_out"] = session.events_left_out
    if count:
        answer["content"].append({"type": "text", "text": json.dumps(count)})
    return answer


def _wrong_arguments(tool: tuple, arguments) -> str | None:
    """Why a tool can't be called with these arguments (as the tool's schema and its signature say), or None."""
    _, properties, function = tool
    if not isinstance(arguments, dict):
        return "arguments are an object of names and values. Nothing was run and the call isn't counted"
    missing = [k for k, (_, _, needed) in properties.items() if needed and k not in arguments]
    try:
        inspect.signature(function).bind(**arguments)
        unbound = None
    except TypeError as e:
        unbound = str(e)
    except ValueError:                          # a callable with no signature to read: let it be called
        unbound = None
    if not missing and unbound is None:
        return None
    why = f"missing {', '.join(missing)}" if missing else unbound
    return (f"the tool can't take these arguments: {why}; it takes {', '.join(properties) or 'none'}. "
            "Nothing was run and the call isn't counted")


def _outcome(name: str, answer: dict) -> dict | None:
    """What of a call's result the record keeps: for a comparison by scenes, whether the bar was met and on
    how many screens and scenes (counts only), what `yomikata calls --trend` reads a script's cost up to; for
    advance_through, its presses, backs and why it stopped, so that a fight's numbers outlast the output."""
    if name not in ("compare", "advance_through") or answer.get("isError"):
        return None
    try:
        result = json.loads(answer["content"][0]["text"])
        bar = result.get("bar")
    except (KeyError, IndexError, TypeError, ValueError, AttributeError):
        return None
    if name == "advance_through":
        return {k: result.get(k) for k in ("presses", "backs", "stopped")}
    if not isinstance(bar, dict):
        return None
    kept = {"bar": bool(bar.get("met")), "screens": bar.get("screens with text"), "scenes": len(bar.get("scenes") or {})}
    if bar.get("re-read offline"):
        kept["reread"] = bar["re-read offline"]       # the screens counted by running the script over snaps again
    return kept


def _call(tool, arguments: dict) -> dict:
    try:
        result = tool(**arguments)
    except HarnessError as e:
        return {"content": [{"type": "text", "text": str(e)}], "isError": True}
    except Exception as e:                      # whatever goes wrong in a tool is that call's, not the session's
        return {"content": [{"type": "text", "text": f"{type(e).__name__}: {e}"}], "isError": True}
    picture = lambda png: {"type": "image", "data": base64.b64encode(png).decode(), "mimeType": "image/png"}  # noqa: E731
    if isinstance(result, tuple) and result[0] == "image":
        return {"content": [picture(result[1])]}
    if isinstance(result, tuple) and result[0] == "both":
        return {"content": [{"type": "text", "text": json.dumps(result[1], ensure_ascii=False)}, picture(result[2])]}
    return {"content": [{"type": "text", "text": json.dumps(result, ensure_ascii=False)}]}


def handle(session: Session, message: dict) -> dict | None:
    """The answer to one message, or None for a notification."""
    method, ident = message.get("method"), message.get("id")
    if ident is None:
        return None
    if method == "initialize":
        result = {"protocolVersion": PROTOCOL, "capabilities": {"tools": {}},
                  "serverInfo": {"name": "yomikata-harness", "version": "0.1.0"}}
    elif method == "ping":
        result = {}
    elif method == "tools/list":
        result = {"tools": describe(session)}
    elif method == "tools/call":
        params = message.get("params") or {}
        result = call(session, params.get("name", ""), params.get("arguments") or {})
    else:
        return {"jsonrpc": "2.0", "id": ident, "error": {"code": -32601, "message": f"no such method: {method}"}}
    return {"jsonrpc": "2.0", "id": ident, "result": result}


GRACE = 60.0       # seconds past a call's own time before the harness gives it up
CLOSING = 5.0      # seconds the core is given to end when the calls are over


def finish(session: Session, leave=os._exit, wait: float = CLOSING, log: IO[str] | None = None) -> bool:
    """Ends the session when the calls are over: the core is unloaded and ended on this thread while a watch
    waits `wait` seconds. A core that doesn't come back from that (flycast's sometimes doesn't) can't be stopped
    from here, so then the watch says so and leaves the process. Either way what was written to scratch (the
    record's lines, states, snaps) is put on the disk first: each record line went out in one write already, so
    none is ever cut short. True when the core ended in time."""
    done = threading.Event()
    scratch, started = getattr(getattr(session, "roots", None), "scratch", None), getattr(session, "started", None)

    def watch() -> None:
        if done.wait(wait):
            return
        print(f"the core didn't end within {wait:g} seconds of the last call; leaving without it "
              "(the record, states and snaps are on disk)", file=log or sys.stderr, flush=True)
        _sync(scratch, started)
        leave(0)

    threading.Thread(target=watch, daemon=True).start()
    try:
        session.close()
    finally:
        done.set()
        _sync(scratch, started)
    return True


def _sync(scratch: Path | None = None, since: float | None = None) -> None:
    """What this run of the harness wrote put on the disk: the files under scratch changed since it started (the
    record, states, snaps, saves) and their folders, each with fsync. Never os.sync(): that flushes every file
    system of the machine, and on a busy server took minutes (96 to 178 s, 2026-12-25)."""
    try:
        sys.stdout.flush()
    except (OSError, ValueError):
        pass
    if scratch is None or since is None:
        return
    folders = set()
    for path in written(scratch, since):
        _fsync(path)
        folders.add(path.parent)
    for folder in sorted(folders):
        _fsync(folder)


def written(scratch: Path, since: float) -> list[Path]:
    """The files under scratch changed since `since` (seconds, as time.time() gives them)."""
    out = []
    for root, _, files in os.walk(scratch):
        for name in files:
            path = Path(root) / name
            try:
                if path.stat().st_mtime >= since:
                    out.append(path)
            except OSError:
                continue
    return out


def _fsync(path: Path) -> None:
    """One file or folder put on the disk; one gone since, or that can't be opened so (a folder on Windows), is
    passed over."""
    try:
        fd = os.open(path, os.O_RDONLY)
    except OSError:
        return
    try:
        os.fsync(fd)
    except OSError:
        pass
    finally:
        os.close(fd)


class Watch:
    """Gives up a call that never comes back. A call stops by itself when its time is up (session.py), but a
    core that hangs inside one frame can't be stopped from here: then the caller is told, and the harness
    ends. What was saved to scratch (states, snaps) stays."""

    def __init__(self, write: IO[str], lock: threading.Lock, seconds: float, leave=os._exit, tick: float = 1.0):
        self.write, self.lock, self.seconds, self.leave, self.tick = write, lock, seconds, leave, tick
        self.current: tuple | None = None       # the id of the call being answered, and when it started
        self.gave_up: list = []                 # the ids of calls given up: their late answers aren't sent
        threading.Thread(target=self._run, daemon=True).start()

    def _run(self) -> None:
        while True:
            time.sleep(self.tick)
            current = self.current
            if current is not None and time.monotonic() - current[1] > self.seconds:
                text = (f"the game didn't come back within {round(self.seconds)} seconds, so the harness is "
                        "stopping. States and snaps already in scratch are kept: start it again and load a state.")
                answer = {"jsonrpc": "2.0", "id": current[0],
                          "result": {"content": [{"type": "text", "text": text}], "isError": True}}
                with self.lock:
                    self.gave_up.append(current[0])
                    self.write.write(json.dumps(answer, ensure_ascii=False) + "\n")
                    self.write.flush()
                self.leave(3)
                return


def serve(session: Session, read: IO[str] = sys.stdin, write: IO[str] = sys.stdout, give_up: float | None = None,
          leave=os._exit, tick: float = 1.0, closing: float = CLOSING) -> None:
    """Answers each line. `give_up` is how long one call may take in all before the harness ends (default: the
    session's own limit and a grace); 0 turns that off. When the lines end the core is given `closing` seconds
    to end (finish)."""
    lock = threading.Lock()
    seconds = session.call_seconds + GRACE if give_up is None else give_up
    watch = Watch(write, lock, seconds, leave, tick) if seconds > 0 else None
    for line in read:
        line = line.strip()
        if not line:
            continue
        try:
            message = json.loads(line)
        except ValueError:
            answer = {"jsonrpc": "2.0", "id": None, "error": {"code": -32700, "message": "not JSON"}}
        else:
            if watch is not None and isinstance(message, dict):
                watch.current = (message.get("id"), time.monotonic())
            answer = handle(session, message) if isinstance(message, dict) else None
            if watch is not None:
                watch.current = None
        if answer is not None:
            with lock:
                if watch is None or answer.get("id") not in watch.gave_up:
                    write.write(json.dumps(answer, ensure_ascii=False) + "\n")
                    write.flush()
    finish(session, leave, closing)
