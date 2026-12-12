"""A Super Famicom core that gives no memory map (snes9x): a script still reads the cartridge, from its file."""

from yomikata.harness.machine import Machine, rom_reader


def hirom(title=b"INVENTED TITLE  "):
    image = bytearray(0x400000)
    image[0xFFC0:0xFFC0 + len(title)] = title
    image[0xFFD5] = 0x31                      # HiROM, fast
    image[0xFFD7] = 0x0C                      # 4 MB
    image[0xFFDC:0xFFE0] = bytes([0x34, 0x12, 0xCB, 0xED])
    return bytes(image)


def test_the_cartridge_answers_where_the_core_maps_nothing():
    class Lib:
        def retro_get_memory_data(self, kind): return None
        def retro_get_memory_size(self, kind): return 0

    class Core:
        maps = []
        lib = Lib()
    machine = Machine.__new__(Machine)
    machine.platform, machine.core, machine.cartridge = "sfc", Core(), b""
    machine.rom = rom_reader("sfc", hirom())
    assert machine.read(0xC0FFC0, 16) == b"INVENTED TITLE  "
    assert machine.read(0x7E0000, 4) == b""                  # no work RAM from this core stub: nothing made up
    machine.rom = None
    assert machine.read(0xC0FFC0, 16) == b""
