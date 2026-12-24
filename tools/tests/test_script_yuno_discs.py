"""Yu-No's script (games/saturn/T-28004G-D1.lua) loads on each disc of the set, whose boot headers differ only in
which disc it is (all three run the same program), and on no other build. Made-up memory; no game text."""

import os
from pathlib import Path

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

ROOT = Path(__file__).resolve().parents[2]


def memory(product: bytes, disc: bytes):
    chunks = {0x06000C20: product, 0x06000C38: disc}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b"\0" * size
    return read


def loads(product: bytes, disc: bytes) -> bool:
    with rd.Reader(memory(product, disc), platform="saturn", game_id="T-28004G-D1") as r:
        try:
            r.load(bundle(ROOT / "games/saturn/T-28004G-D1.lua"), "T-28004G-D1.lua")
        except Exception:                # the script's build check refuses with error(…)
            return False
    return True


@pytest.mark.parametrize("disc", [b"CD-1/3", b"CD-2/3", b"CD-3/3"])
def test_each_disc_of_the_set(disc):
    assert loads(b"T-28004G  V1.002", disc)


@pytest.mark.parametrize("product, disc", [(b"T-28004G  V1.001", b"CD-1/3"), (b"T-28004G  V1.002", b"CD-1/2"),
                                           (b"T-28004G  V1.002", b"CD-4/3")])
def test_another_build(product, disc):
    assert not loads(product, disc)
