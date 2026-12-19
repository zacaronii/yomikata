"""A Mega Drive's VDP beside its video memory: CRAM, VSRAM and the registers, as genesis_plus_gx built with
tools/cores/genesis_plus_gx-vdp-map.patch describes them in its map, kept as regions read from 0."""
import ctypes as C
from pathlib import Path


def _machine(maps):
    from yomikata.harness.machine import Machine

    class Core:
        def video_ram(self):
            return None
    core = Core()
    core.maps = maps
    machine = Machine.__new__(Machine)
    machine.platform, machine.core = "md", core
    return machine


def test_a_mega_drives_vdp_parts_are_kept_in_the_consoles_order():
    """The core keeps CRAM as 9 bits a colour (BBBGGGRRR) and VSRAM as words, both in the host's order (little-
    endian), the registers a byte each: the regions have them as the console does, CRAM 0000BBB0GGG0RRR0 and
    VSRAM big-endian, VSRAM's 40 words and not the core's spare ones."""
    colours = [(k * 37) & 0x1FF for k in range(64)]                   # invented colours, the core's 9 bits each
    cram = b"".join(c.to_bytes(2, "little") for c in colours)
    vsram = b"".join(((k * 11) & 0x7FF).to_bytes(2, "little") for k in range(64))
    registers = bytes((0x04, 0x64, 0x30, 0x38, 0x07, 0x78) + (0,) * 5 + (0x03, 0x81, 0x3D, 0, 2, 1, 0x94, 0x9C)
                      + (0,) * 13)
    held = [C.create_string_buffer(b, len(b)) for b in (cram, vsram, registers)]
    machine = _machine([(0x80C00000, 0x80, C.addressof(held[0])), (0x80C10000, 0x80, C.addressof(held[1])),
                        (0x80C20000, 0x20, C.addressof(held[2]))])
    regions = machine.regions()
    for k, c in enumerate(colours):
        blue, green, red = c >> 6, (c >> 3) & 7, c & 7
        assert int.from_bytes(regions["cram"][2 * k:2 * k + 2], "big") == blue << 9 | green << 5 | red << 1
    assert len(regions["cram"]) == 0x80 and len(regions["vsram"]) == 0x50
    assert [int.from_bytes(regions["vsram"][2 * k:2 * k + 2], "big") for k in range(40)] == \
        [(k * 11) & 0x7FF for k in range(40)]
    assert regions["vdp"] == registers
    assert regions["vdp"][2] << 10 == 0xC000 and regions["vdp"][13] << 10 == 0xF400   # plane A, the hscroll table


def test_the_vdp_parts_are_only_kept_where_the_core_maps_them_whole():
    """The official build has no map: no parts. A part the map gives short is left out; the others are kept."""
    assert _machine([]).regions() == {}
    held = C.create_string_buffer(bytes(0x80), 0x80)
    regions = _machine([(0x80C00000, 0x80, C.addressof(held)), (0x80C10000, 0x40, C.addressof(held))]).regions()
    assert set(regions) == {"cram"}


def test_the_vdp_parts_are_read_from_0_and_main_memory_is_not_answered_from_them():
    """They have no console address: a script reads them from 0 (mem.region), and over a snap main memory reads
    don't land in them. A script may say it needs them."""
    from yomikata.harness.machine import region_names, region_starts
    from yomikata.run import with_regions
    assert {"cram", "vsram", "vdp", "vram"} <= region_names("md")
    assert not {"cram", "vsram", "vdp"} & set(region_starts("md"))
    assert not {"cram", "vsram", "vdp"} & region_names("snes")
    over = with_regions(lambda a, n: b"\x11" * n, "md", {"cram": bytes(0x80), "vdp": bytes(0x20)})
    assert over(0, 2) == b"\x11\x11"


def test_the_image_applies_the_vdp_map_patch_after_the_video_ram_one():
    """The harness image builds the core with both patches, the map's after the video memory's."""
    root = Path(__file__).resolve().parents[2]
    docker = (root / "tools" / "Dockerfile.harness").read_text(encoding="utf-8")
    video = docker.index("genesis_plus_gx-video-ram.patch \\")
    assert video < docker.index("git apply /src/patches/genesis_plus_gx-vdp-map.patch")
    patch = (root / "tools" / "cores" / "genesis_plus_gx-vdp-map.patch").read_text(encoding="utf-8")
    for start in ("0x80C00000", "0x80C10000", "0x80C20000"):
        assert start in patch
