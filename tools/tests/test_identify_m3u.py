"""A playlist (.m3u) is identified by the first disc it lists; made-up images."""

import json
from pathlib import Path

import pytest

from yomikata.identify import DiscError, identify

VECTORS = json.loads((Path(__file__).parent / "identify-vectors" / "sfc.json").read_text())


def image(v: dict) -> bytes:
    rom = bytearray(v["size"])
    at = int(v["header_at"], 16)
    rom[at:at + 0x30] = bytes.fromhex(v["header"])
    return bytes(512) * v["copier_header"] + bytes(rom)


def test_the_first_listed_disc_names_the_game(tmp_path):
    v = VECTORS[0]
    (tmp_path / "one.sfc").write_bytes(image(v))
    (tmp_path / "two.sfc").write_bytes(b"not a game")
    (tmp_path / "game.m3u").write_text("# made up\n\none.sfc\ntwo.sfc\n")
    assert identify(tmp_path / "game.m3u").id == v["id"]


def test_an_empty_playlist_is_refused(tmp_path):
    (tmp_path / "game.m3u").write_text("# nothing\n")
    with pytest.raises(DiscError, match="names no disc"):
        identify(tmp_path / "game.m3u")
