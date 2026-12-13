"""What `yomikata validate` refuses because no host or client could use it: each change below, made to a copy of one
of the catalog's games, has to be named. And the index's scripts under the other discs of a set. No game text."""

import json
import shutil
from pathlib import Path

import pytest

from yomikata import catalog, tbl

ROOT = Path(__file__).resolve().parents[2]
FILES = ["games/gba/AGB-AE7J", "games/ps2/SLPM-66513", "games/ps2/SLPM-65242", "games/ps1/SLPS-02000", "games/nds/AGCJ",
         "games/psp/NPJH50515", "games/ps1/SLPS-01160", "games/gc/G8MJ01", "games/dc/HDR-0152-D1", "games/n64/NUS-NAFJ"]


@pytest.fixture
def copy(tmp_path):
    for folder in ("lib", "schema", "tables"):
        shutil.copytree(ROOT / folder, tmp_path / folder)
    (tmp_path / "runtime/include").mkdir(parents=True)
    shutil.copy(ROOT / "runtime/include/yomikata_reader.h", tmp_path / "runtime/include")
    for name in FILES:
        (tmp_path / name).parent.mkdir(parents=True, exist_ok=True)
        for path in (ROOT / name).parent.glob(Path(name).name + ".*"):
            shutil.copy(path, tmp_path / name.rsplit("/", 1)[0])
    assert [str(p) for p in catalog.validate(tmp_path)] == []
    return tmp_path


def said(root):
    return " | ".join(str(p) for p in catalog.validate(root))


def entry(root, name, **fields):
    path = root / f"{name}.json"
    path.write_text(json.dumps({**json.loads(path.read_text(encoding="utf-8")), **fields}), encoding="utf-8")


def script(root, name, old, new):
    path = root / f"{name}.lua"
    text = path.read_text(encoding="utf-8")
    assert old in text
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


@pytest.mark.parametrize("name, old, new", [
    ("games/ps2/SLPM-65242", "build SLPM-65242-d60da6d4", "build SLPM-65242"),                  # no CRC: was so
    ("games/ps2/SLPM-65242", "build SLPM-65242-d60da6d4", "build SLPM-65242-D60DA6D4"),
    ("games/ps2/SLPM-65242", "build SLPM-65242-d60da6d4", "build SLPM-65243-d60da6d4"),          # another game's
    ("games/gba/AGB-AE7J", "build 9dc30368", "build AGB-AE7J"),
    ("games/ps1/SLPS-02000", "build 8ba95c45e7c38ae944b74d9a75cb565c36d6a906", "build SLPS-02000"),   # its hash is known
    ("games/gc/G8MJ01", "build G8MJ01-00", "build G8MJ01"),
    ("games/dc/HDR-0152-D1", "build HDR-0152-D1-V1.003", "build HDR-0152-D1-1.003"),
    ("games/n64/NUS-NAFJ", "build NUS-NAFJ-00", "build NUS-NAFJ-0"),
])
def test_a_build_no_host_gives(copy, name, old, new):
    script(copy, name, old, new)
    assert "a build is" in said(copy)


def test_a_build_the_entry_does_not_have(copy):
    script(copy, "games/gba/AGB-AE7J", "build 9dc30368", "build 9dc30369")
    assert "isn't in the entry's versions" in said(copy)


def test_a_region_no_host_has(copy):
    script(copy, "games/gba/AGB-AE7J", "-- reader: no hooks", "-- reader: no hooks\n-- reader: needs vrma")
    assert "needs vrma" in said(copy)


def test_a_region_hosts_have(copy):
    script(copy, "games/gba/AGB-AE7J", "-- reader: no hooks", "-- reader: no hooks\n-- reader: needs vram, iwram")
    assert said(copy) == ""


def test_a_runtime_there_is_not(copy):
    script(copy, "games/gba/AGB-AE7J", "-- reader: no hooks", "-- reader: no hooks\n-- reader: runtime 99")
    assert "needs reader runtime 99" in said(copy)


@pytest.mark.parametrize("rule, word", [
    ({"regex": "(abc", "replace": ""}, "unterminated"),
    ({"regex": "(?<=a)b", "replace": ""}, "portable"),
    ({"regex": "(?P<n>a)b", "replace": ""}, "portable"),
    ({"regex": "(a)b", "replace": "$2"}, "no group $2"),
    ({"remap": {"ab": "x"}}, "single characters"),
])
def test_a_cleanup_no_client_can_apply(copy, rule, word):
    entry(copy, "games/nds/AGCJ", cleanup=[rule])
    assert word in said(copy)
    entry(copy, "games/nds/AGCJ", cleanup=[])
    hooks = json.loads((copy / "games/psp/NPJH50515.json").read_text(encoding="utf-8"))["hooks"]
    entry(copy, "games/psp/NPJH50515", hooks=[{**hooks[0], "cleanup": [rule]}])
    assert word in said(copy)


@pytest.mark.parametrize("change, word", [({"register": "zz"}, "isn't a register"), ({"charset": "table"}, "no client"),
                                          ({"versions": ["0" * 40]}, "isn't in the entry's versions")])
def test_a_hook_no_client_can_use(copy, change, word):
    hooks = json.loads((copy / "games/psp/NPJH50515.json").read_text(encoding="utf-8"))["hooks"]
    entry(copy, "games/psp/NPJH50515", hooks=[{**hooks[0], **change}])
    assert word in said(copy)


def test_widths_that_do_not_fit_the_table(copy):
    entry(copy, "games/nds/AGCJ", unit=1)
    assert "the tables' shortest code has 2 bytes" in said(copy)
    entry(copy, "games/nds/AGCJ", unit=2, controls={"FF": "end"})
    assert "controls: FF has 1 bytes" in said(copy)
    entry(copy, "games/nds/AGCJ", controls={})
    entry(copy, "games/ps1/SLPS-01160", unit=2)
    assert "the tables' shortest code has 1 bytes" in said(copy)


def test_a_code_that_begins_a_longer_one(copy):
    for path in (copy / "tables/ps1/SLPS-01160.tbl", copy / "games/ps1/SLPS-01160.tbl"):
        with path.open("a", encoding="utf-8") as f:
            f.write("F9=ん\n")
    assert "begins with another code" in said(copy)


def test_cutting_codes_of_two_widths():
    table = tbl.parse("4A=あ\n4B=い\nF90C=山\nF94A=川\n/00\n")
    # A kanji's second byte that is also a kana's code; a kanji the table lacks; a byte it lacks; half a code last.
    data = bytes.fromhex("4A F90C F94A 4B F9FF 4A 77 00 F9")
    assert [c.hex().upper() for c in tbl.cut(data, table, 1)] == ["4A", "F90C", "F94A", "4B", "F9FF", "4A", "77", "00"]
    assert tbl.cut(bytes.fromhex("01000200FF"), tbl.parse("0100=あ\n"), 2) == [b"\1\0", b"\2\0"]


@pytest.mark.parametrize("data, codes", [
    ("4A", ["4A"]),                         # a one-byte code, and nothing after it
    ("F90C 4A", ["F90C", "4A"]),
    ("4A 00", ["4A", "00"]),                # an end code last
    ("4A F9", ["4A"]),                      # a longer code cut off
    ("F9", []),
    ("", []),
])
def test_cutting_to_the_very_end(data, codes):
    table = tbl.parse("4A=あ\n4B=い\nF90C=山\nF94A=川\n/00\n")
    assert [c.hex().upper() for c in tbl.cut(bytes.fromhex(data), table, 1)] == codes


@pytest.mark.parametrize("name, fields, word", [
    ("games/nds/AGCJ", {"cleanup": [{"regex": "a"}]}, "cleanup/0"),                 # no replace
    ("games/nds/AGCJ", {"cleanup": "a"}, "cleanup: "),
    ("games/nds/AGCJ", {"cleanup": ["a"]}, "cleanup/0"),
    ("games/nds/AGCJ", {"aliases": 1}, "aliases: "),
    ("games/nds/AGCJ", {"tables": 1}, "tables: "),
    ("games/nds/AGCJ", {"controls": ["FF"]}, "controls: "),
    ("games/nds/AGCJ", {"unit": "2"}, "unit: "),
    ("games/nds/AGCJ", {"versions": ["a"]}, "versions/0"),
    ("games/nds/AGCJ", {"versions": [{"header_crc32": 1}]}, "versions/0"),
    ("games/psp/NPJH50515", {"hooks": ["a"]}, "hooks/0"),
    ("games/psp/NPJH50515", {"hooks": {"a": 1}}, "hooks: "),
    ("games/psp/NPJH50515", {"hooks": [{}]}, "hooks/0"),
    ("games/psp/NPJH50515", {"versions": ["a"]}, "versions/0"),
    ("games/psp/NPJH50515", {"layouts": ["a"]}, "layouts/0"),
])
def test_an_entry_of_the_wrong_shape_is_named(copy, name, fields, word):
    entry(copy, name, **fields)
    assert f"{name}.json: {word}" in said(copy)


@pytest.mark.parametrize("text", ["[]", "1", "{", "null"])
def test_an_entry_that_is_no_entry(copy, text):
    (copy / "games/nds/AGCJ.json").write_text(text, encoding="utf-8")
    assert "games/nds/AGCJ.json: " in said(copy)


def test_a_script_is_listed_under_the_discs_with_the_same_program(copy):
    index = catalog.build_index(copy)
    first = index["scripts"]["SLPS-02000"]
    for disc in ("SLPS-02001", "SLPS-02002", "SLPS-02003"):
        assert index["scripts"][disc] == {**first, "alias_of": "SLPS-02000"}
    assert "SLPS-01161" in index["entries"] and "SLPS-01161" not in index["scripts"]        # another program
    assert list(catalog.build_scripts(copy)) == sorted(f"scripts/{n.split('/', 1)[1]}.lua" for n in FILES
                                                       if (copy / f"{n}.lua").is_file())


def test_a_ps2_alias_has_its_own_serial_in_its_build(copy):
    e = json.loads((copy / "games/ps2/SLPM-65242.json").read_text(encoding="utf-8"))
    sha = e["versions"][0]["exe_sha1"]
    entry(copy, "games/ps2/SLPM-65242", aliases=["SLPM-65999"], versions=[*e["versions"], {"id": "SLPM-65999", "exe_sha1": sha}])
    assert catalog.build_index(copy)["scripts"]["SLPM-65999"]["builds"] == ["SLPM-65999-d60da6d4"]


def test_the_index_says_when_a_table_alone_changed(copy):
    before = catalog.build_index(copy)["entries"]["AGCJ"]
    with (copy / "tables/nds/AGCJ.tbl").open("a", encoding="utf-8") as f:
        f.write("# a remark\n")
    after = catalog.build_index(copy)["entries"]["AGCJ"]
    assert before["sha256"] == after["sha256"] and before["tables"] != after["tables"]
