"""A DS's snap keeps the ARM9's DTCM beside main memory, where melonDS DS's map puts it (0x0E000000)."""

import ctypes as C

from yomikata.harness.machine import Machine, region_starts


def test_a_ds_snap_keeps_the_dtcm_as_a_region():
    main, dtcm = C.create_string_buffer(b"main" + bytes(0x400000 - 4)), C.create_string_buffer(b"fast" + bytes(0x4000 - 4))
    maps = [(0x02000000, 0x400000, C.addressof(main)), (0x0E000000, 0x4000, C.addressof(dtcm))]

    class Core:
        def video_ram(self): return b""
        def ram(self): return main.raw[:0x400000]
        def ram_base(self): return None
    machine = Machine.__new__(Machine)
    machine.platform, machine.core = "nds", Core()
    machine.core.maps = maps
    assert machine.regions()["dtcm"][:4] == b"fast" and len(machine.regions()["dtcm"]) == 0x4000
    assert region_starts("nds")["dtcm"] == 0x0E000000
    machine.core.maps = maps[:1]                       # a core that maps no DTCM: no region, as before
    assert "dtcm" not in machine.regions()
