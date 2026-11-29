import argparse
import gzip

import numpy as np
import pytest
from PIL import Image

from yomikata import cli
from yomikata.contrast import contrast, find_text
from yomikata.replay import steps
from yomikata.replay.steps import Step


class FakeCore:
    """Counts frames; RAM byte 0 is the number of frames a button was held, byte 1 the frame count."""

    def __init__(self, drawn=True):
        self.frames, self.held, self.log, self.drawn = 0, 0, [], drawn

    def run(self, frames=1, hold=None):
        self.frames += frames
        self.held += frames if hold else 0
        self.log.append((frames, sorted(hold or ())))
        self.drawn = True

    def ram(self):
        return bytes([self.held % 256, self.frames % 256]) + bytes(14)

    def frame_rgb(self):
        return np.full((240, 320, 3), self.frames % 256, dtype=np.uint8) if self.drawn else None

    def save_state(self):
        return b"state at %d" % self.frames


def test_parse_reads_steps_and_repeats():
    assert steps.parse("wait:600, start:4, snap") == [Step("wait", 600), Step("hold", 4, frozenset({"start"})), Step("snap")]
    assert steps.parse("up+a:2,save:before-choice,sheet") == \
        [Step("hold", 2, frozenset({"up", "a"})), Step("save", name="before-choice"), Step("sheet")]
    assert steps.parse("2x(a:4,2x(wait:1),snap),wait:3") == \
        [Step("hold", 4, frozenset({"a"})), Step("wait", 1), Step("wait", 1), Step("snap")] * 2 + [Step("wait", 3)]
    assert steps.parse("") == []


@pytest.mark.parametrize("text", ["jump:3", "a", "wait:x", "snap:2", "save:../x", "2x(a:1", "a:1)", "up+fire:2"])
def test_parse_refuses_what_it_doesnt_know(text):
    with pytest.raises(ValueError):
        steps.parse(text)


def test_run_writes_snaps_states_and_a_sheet(tmp_path):
    core = FakeCore()
    lines = steps.run(core, steps.parse("wait:10,3x(a:4,wait:6,snap),save:here,sheet"), tmp_path, {"held": 0, "frames": 1})
    assert core.log[:3] == [(10, []), (4, ["a"]), (6, [])]
    assert lines == ["s000 held=4 frames=20", "s001 held=8 frames=30", "s002 held=12 frames=40"]
    assert gzip.decompress((tmp_path / "s001.ram.gz").read_bytes())[:2] == bytes([8, 30])
    assert Image.open(tmp_path / "s002.png").getpixel((0, 0)) == (40, 40, 40)
    assert gzip.decompress((tmp_path / "here.state.gz").read_bytes()) == b"state at 40"
    assert gzip.decompress((tmp_path / "end.state.gz").read_bytes()) == b"state at 40"
    assert Image.open(tmp_path / "sheet.png").size == (1280, 240)                    # three snaps and the sheet frame


def test_a_snap_before_the_first_frame_keeps_its_place_on_the_sheet(tmp_path):
    steps.run(FakeCore(drawn=False), steps.parse("snap,wait:5,snap"), tmp_path)      # right after a savestate
    sheet = Image.open(tmp_path / "sheet.png")
    assert sheet.getpixel((10, 10)) == (0, 0, 0) and sheet.getpixel((330, 10)) == (5, 5, 5)
    assert (tmp_path / "s000.ram.gz").is_file() and (tmp_path / "s001.png").is_file()


def test_contrast_finds_the_byte_that_says_so():
    def ram(waiting, noise):
        r = bytearray(64)
        r[10], r[20], r[30], r[40] = (1 if waiting else noise % 3 * 2), noise, 7, (5 if waiting else 5 * (noise % 2))
        return bytes(r)
    hits = contrast([ram(True, n) for n in (1, 2, 3)], [ram(False, n) for n in (4, 5, 6)])
    assert hits == [(10, 1, [0, 2, 4])]             # 20 changes within the group, 30 never differs, 40 is 5 elsewhere too


def test_find_text_gives_offsets_per_charset():
    ram = bytes(100) + "学校".encode("cp932") + bytes(50) + "学校".encode("utf-16-le") + bytes(9) + "学校".encode("cp932")
    assert find_text(ram, "学校") == {"shift_jis": [100, 167], "utf16le": [154]}
    assert find_text(ram, "先生") == {}
    script_only = bytes(100) + "学校".encode("cp932") + bytes(200)
    assert find_text(ram, "学校", absent=[script_only]) == {"shift_jis": [167], "utf16le": [154]}


def test_cli_prints_addresses_not_text(tmp_path, capsys):
    a, b = tmp_path / "a.ram.gz", tmp_path / "b.ram"
    a.write_bytes(gzip.compress(bytes(16) + "学校".encode("cp932") + b"\x01" + bytes(11)))
    b.write_bytes(bytes(32))
    assert cli.main(["find", "学校", str(a), str(b)]) == 0
    assert capsys.readouterr().out == "a.ram.gz shift_jis 0x80000010\n"
    assert cli.main(["find", "学校", str(a), "--absent", str(a)]) == 0
    assert capsys.readouterr().out == ""
    assert cli.main(["contrast", "--same", str(a), "--other", str(b), "--platform", "psp"]) == 0
    assert capsys.readouterr().out.splitlines()[-2:] == ["0x08000014 1, otherwise 0", "5 byte(s)"]


def test_cli_takes_core_options_as_key_value():
    assert cli._option("pcsx_rearmed_memcard1=libretro") == ("pcsx_rearmed_memcard1", "libretro")
    assert cli._option("a=b=c") == ("a", "b=c")
    for odd in ("libretro", "=libretro"):
        with pytest.raises(argparse.ArgumentTypeError):
            cli._option(odd)


def test_a_cartridge_core_gets_the_file(tmp_path):
    """A core that doesn't ask for a full path is handed the game's bytes; one that does gets only the path."""
    from yomikata.replay.libretro import Core

    class FakeLib:
        def __init__(self, need_fullpath):
            self.need_fullpath, self.got = need_fullpath, None

        def retro_get_system_info(self, info):
            info._obj.need_fullpath = self.need_fullpath

        def retro_load_game(self, info):
            self.got = bytes((C.c_char * info._obj.size).from_address(info._obj.data)) if info._obj.data else None
            return True

        def retro_get_system_av_info(self, av):
            av._obj.fps = 60.0

        def retro_set_controller_port_device(self, port, device):
            self.pad = (port, device)

    import ctypes as C
    game = tmp_path / "game.sfc"
    game.write_bytes(b"made up\x00bytes")
    for need_fullpath, want in ((False, b"made up\x00bytes"), (True, None)):
        core = Core.__new__(Core)
        core.lib = FakeLib(need_fullpath)
        core.load_game(game)
        assert core.lib.got == want
    # A core that won't load says why when its OpenGL context couldn't be made (Dolphin without Mesa's EGL).
    class Refusing(FakeLib):
        def retro_load_game(self, info):
            return False
    core = Core.__new__(Core)
    core.lib, core.gl_error = Refusing(True), "EGL has no display to offer"
    with pytest.raises(RuntimeError, match="couldn't load .*asked for OpenGL, and EGL has no display"):
        core.load_game(game)


def test_a_snap_keeps_video_memory_when_the_core_gives_it(tmp_path):
    class WithVideo(FakeCore):
        def video_ram(self):
            return b"made up video memory"

    steps.run(WithVideo(), steps.parse("wait:2,snap"), tmp_path / "a")
    assert gzip.decompress((tmp_path / "a/s000.vram.gz").read_bytes()) == b"made up video memory"
    steps.run(FakeCore(), steps.parse("wait:2,snap"), tmp_path / "b")
    assert not (tmp_path / "b/s000.vram.gz").exists()


def test_a_core_gets_its_options_defaults_and_a_log():
    """An option the harness wasn't given is answered with the core's own default (the first value it declared),
    and a core that asks for a log function gets one, which keeps what it logs: mednafen's PC Engine core crashed
    on loading without either."""
    import ctypes as C
    from yomikata.replay import libretro
    core = libretro.Core.__new__(libretro.Core)
    core.options, core.variables, core._defaults, core.log = {b"given": b"mine"}, {}, {}, []
    core._cbs = [None] * 6 + [libretro.LOG_CB(core._log)]
    declared = (libretro.Variable * 3)(libretro.Variable(b"cd_speed", b"CD speed; 1x|2x|4x"),
                                       libretro.Variable(b"given", b"Something; a|b"), libretro.Variable(None, None))
    assert core._env(libretro.ENV_SET_VARIABLES, C.cast(declared, C.c_void_p))
    asked = libretro.Variable(b"cd_speed", None)
    assert core._env(libretro.ENV_GET_VARIABLE, C.cast(C.pointer(asked), C.c_void_p)) and asked.value == b"1x"
    asked = libretro.Variable(b"given", None)
    assert core._env(libretro.ENV_GET_VARIABLE, C.cast(C.pointer(asked), C.c_void_p)) and asked.value == b"mine"
    asked = libretro.Variable(b"never_declared", None)
    assert not core._env(libretro.ENV_GET_VARIABLE, C.cast(C.pointer(asked), C.c_void_p))
    where = C.c_void_p()
    assert core._env(libretro.ENV_GET_LOG_INTERFACE, C.cast(C.pointer(where), C.c_void_p)) and where.value
    name = C.create_string_buffer(b"disc.iso")              # a core passes its arguments after the format
    libretro.LOG_CB(where.value)(1, b"Loading %s...\n", C.addressof(name), *[0] * (libretro.LOG_ARGS - 1))
    assert core.log == ["Loading disc.iso..."]


def test_a_cores_warnings_are_kept_apart_and_its_log_kept_from_a_level():
    """A core's warnings and errors are kept in a list of their own, so that its debug lines can't push them out
    of the last 200; the log keeps the lines at its level or above (debug, all of them, unless told)."""
    from yomikata.replay import libretro
    core = libretro.Core.__new__(libretro.Core)
    core.log = []
    callback = libretro.LOG_CB(core._log)

    def log(level, fmt):                                    # a line with nothing to fill in
        callback(level, fmt, *[0] * libretro.LOG_ARGS)
    for k in range(250):
        log(0, b"busy\n")
    log(2, b"a service isn't there\n")
    log(3, b"stopped\n")
    assert core.warnings == ["warn: a service isn't there", "error: stopped"] and core.log[-1] == "stopped"
    core.log, core.warnings, core.log_level = [], [], libretro.LOG_LEVELS["warn"]
    log(0, b"busy\n")
    log(1, b"said\n")
    log(2, b"careful\n")
    assert core.log == ["careful"] and core.warnings == ["warn: careful"]


def test_touch_answers_the_pointer_at_the_sticks_place():
    """A DS's touch screen is libretro's pointer: while "touch" is held, it is pressed at the stick's place, -1 to 1
    across the picture as -0x7FFF to 0x7FFF; the pad's buttons are unchanged by it."""
    from yomikata.replay import libretro
    core = libretro.Core.__new__(libretro.Core)
    core.asked, core.held, core.stick = set(), {"touch", "a"}, (0.5, -0.25)
    P = libretro.DEVICE_POINTER
    assert core._input(0, P, 0, 2) == 1 and core._input(0, P, 0, 0) == round(0.5 * 0x7FFF)
    assert core._input(0, P, 0, 1) == round(-0.25 * 0x7FFF)
    assert core._input(0, libretro.DEVICE_JOYPAD, 0, libretro.JOYPAD_MASK) == 1 << libretro.JOYPAD["a"]
    core.held = {"a"}
    assert core._input(0, P, 0, 2) == 0 and core._input(0, P, 0, 0) == 0


def test_a_core_s_refused_requests_are_counted_by_name():
    """What the harness doesn't give a core is refused and counted, by the command's number and name, with libretro's
    experimental flag kept apart: so a core that waits on something can be told from the list."""
    from yomikata.replay import libretro
    core = libretro.Core.__new__(libretro.Core)
    core.options, core.variables, core._defaults, core.log, core.refused = {}, {}, {}, [], {}
    assert not core._env(45, None)                              # GET_VFS_INTERFACE
    assert not core._env(45, None)
    assert not core._env(libretro.ENV_EXPERIMENTAL | 47, None)  # GET_AUDIO_VIDEO_ENABLE, asked as experimental
    assert not core._env(999, None)
    assert core.refusals() == [{"command": 45, "name": "GET_VFS_INTERFACE", "times": 2},
                               {"command": 999, "name": "?", "times": 1},
                               {"command": 47, "name": "GET_AUDIO_VIDEO_ENABLE", "experimental": True, "times": 1}]


def test_pace_realtime_sleeps_to_the_cores_rate_and_does_not_burst_to_catch_up():
    """With pace realtime each frame waits until it is due at the core's fps; a frame far behind (more than
    PACE_SLACK frames) starts the clock again instead of running the missed frames at once."""
    from yomikata.replay import libretro
    core = libretro.Core.__new__(libretro.Core)
    core.fps, core._due = 50.0, None
    now, slept = [10.0], []
    clock = lambda: now[0]

    def sleep(seconds):
        slept.append(round(seconds, 6))
        now[0] += seconds
    core._wait_for_frame(clock, sleep)                  # the first frame: no wait, the next due 0.02 on
    now[0] += 0.005
    core._wait_for_frame(clock, sleep)                  # 0.005 in: waits the 0.015 left
    core._wait_for_frame(clock, sleep)                  # straight after: waits a whole period
    now[0] += 1.0                                       # far behind: no wait, and no burst after it
    core._wait_for_frame(clock, sleep)
    core._wait_for_frame(clock, sleep)
    assert slept == [0.015, 0.02, 0.02]


def test_a_core_s_discs_are_taken_and_changed_through_its_disk_control():
    """A core that gives its disk control (the extended set, once told the frontend knows version 1) has its discs
    counted, labelled and changed: the tray opened, the disc put in, the tray closed."""
    import ctypes as C
    from yomikata.replay import libretro
    core = libretro.Core.__new__(libretro.Core)
    core.options, core.variables, core._defaults, core.log, core.refused, core.discs = {}, {}, {}, [], {}, None
    calls, state = [], {"index": 0, "out": False}
    labels = [b"Disc 1", b"Disc 2"]

    def label(i, buf, size):
        C.memmove(buf, labels[i] + b"\0", len(labels[i]) + 1)
        return True
    funcs = dict(
        set_eject_state=libretro._BOOL_BOOL(lambda out: calls.append(("eject", out)) or state.update(out=out) or True),
        get_eject_state=libretro._BOOL_VOID(lambda: state["out"]),
        get_image_index=libretro._UINT_VOID(lambda: state["index"]),
        set_image_index=libretro._BOOL_UINT(lambda i: calls.append(("disc", i)) or state.update(index=i) or True),
        get_num_images=libretro._UINT_VOID(lambda: 2),
        replace_image_index=libretro._BOOL_UINT_INFO(lambda i, info: False),
        add_image_index=libretro._BOOL_VOID(lambda: False),
        set_initial_image=libretro._BOOL_UINT_STR(lambda i, path: True),
        get_image_path=libretro._BOOL_UINT_BUF(lambda i, buf, size: False),
        get_image_label=libretro._BOOL_UINT_BUF(label))
    given = libretro.DiskControlExt(**funcs)
    version = C.c_uint(0)
    assert core._env(libretro.ENV_GET_DISK_CONTROL_VERSION, C.cast(C.pointer(version), C.c_void_p)) and version.value == 1
    assert core._env(libretro.ENV_SET_DISK_CONTROL_EXT, C.cast(C.pointer(given), C.c_void_p))
    assert core.disc_count() == 2 and core.disc_index() == 0 and core.disc_labels() == ["Disc 1", "Disc 2"]
    core.set_disc(1)
    assert calls == [("eject", True), ("disc", 1), ("eject", False)] and core.disc_index() == 1
    with pytest.raises(RuntimeError):
        core.set_disc(2)
    assert core.refusals() == []


def test_a_playlists_discs_are_named_as_the_core_names_them(tmp_path):
    """The path given to start on a disc is the disc's own, as pcsx_rearmed builds it from the playlist (its folder, a
    slash, the line; a whole path as it is): the playlist's own path would not match and the core starts on disc 1."""
    from yomikata.replay import libretro
    folder = tmp_path / "Made Up (Japan)"
    folder.mkdir()
    playlist = folder / "Made Up (Japan).m3u"
    playlist.write_text("Made Up (Japan) (Disc 1).chd\r\n\n# a note\n/elsewhere/Made Up (Disc 2).chd\nMade Up (Disc 3).chd")
    assert libretro.playlist_entries(playlist) == [f"{folder}/Made Up (Japan) (Disc 1).chd", "/elsewhere/Made Up (Disc 2).chd",
                                                  f"{folder}/Made Up (Disc 3).chd"]
