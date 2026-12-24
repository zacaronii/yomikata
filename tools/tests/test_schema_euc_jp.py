"""An entry may say its text is EUC-JP in memory, as a layout's charset already may; an encoding no client knows
is still refused. No game text."""

import json
from pathlib import Path

import pytest
from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[2]
SCHEMA = json.loads((ROOT / "schema/entry.schema.json").read_text(encoding="utf-8"))
ENTRY = {"id": "SLPS-99999", "platform": "ps2", "title": "て", "title_romaji": "Te", "versions": [],
         "status": "auto", "sources": ["made up"], "notes": ""}


def problems(encoding):
    return list(Draft202012Validator(SCHEMA).iter_errors({**ENTRY, "encoding": encoding}))


@pytest.mark.parametrize("encoding", ["euc_jp", "shift_jis", "utf32le"])
def test_an_encoding_clients_know(encoding):
    assert problems(encoding) == []


@pytest.mark.parametrize("encoding", ["eucjp", "EUC-JP", "big5"])
def test_an_encoding_no_client_knows(encoding):
    assert problems(encoding) != []
