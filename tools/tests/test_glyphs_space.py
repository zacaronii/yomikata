"""A script's dictionary of glyph pictures may name a blank picture the ideographic space (U+3000)."""

from pathlib import Path

from yomikata import catalog

REPO = Path(__file__).resolve().parents[2]


def test_a_blank_picture_may_be_the_ideographic_space(tmp_path):
    (tmp_path / "schema").mkdir()
    (tmp_path / "schema" / "entry.schema.json").write_text(
        (REPO / "schema" / "entry.schema.json").read_text(encoding="utf-8"), encoding="utf-8")
    (tmp_path / "games" / "ps1").mkdir(parents=True)
    (tmp_path / "tables").mkdir()
    script = tmp_path / "games" / "ps1" / "SLPS-99999.lua"
    script.write_text("-- reader: title 題 (Title)\n-- reader: reads a line\n-- reader: version 1.0\n"
                      f"-- reader: build {'a' * 40}\n-- reader: no hooks\n-- reader: no layout none\n"
                      'local glyphs = reader.data("glyphs")\n', encoding="utf-8")
    script.with_suffix(".glyphs").write_text("006C48ABAE2FDCB3=美\n0C8210784D8AF5A5=　\n", encoding="utf-8")
    assert catalog.validate(tmp_path) == []
    script.with_suffix(".glyphs").write_text("0C8210784D8AF5A5= \n", encoding="utf-8")
    assert [str(p) for p in catalog.validate(tmp_path)] == [
        "games/ps1/SLPS-99999.glyphs: line 1: expected 16 hex digits, = and one character"]
