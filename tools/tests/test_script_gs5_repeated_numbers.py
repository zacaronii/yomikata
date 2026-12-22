"""Gyakuten Saiban 5 (games/3ds/CTR-P-AGKJ.lua, lib/gyakuten3ds.lua): a scene's markup can hold parts that number
their pages from 0 again, so a page number can come twice; the page's rows are those of the copy whose text is
the said page. Invented text."""

from test_script_gs5_layout import Run, cells, typed

TWICE = ("<E800 3>ほかの\r\nページ<PAGE>"
         "<E800 4>まだ<PAGE>"
         "<E800 3>あいうえ\r\nおか<PAGE>")


def test_a_number_used_twice_takes_the_copy_whose_text_is_the_page():
    run = Run()
    typed(run, "あいうえおか", 3, markup=TWICE)
    assert run.said() == ["あいうえおか"]
    assert run.layouts()[-1]["glyphs"] == cells(["あいうえ", "おか"])


def test_the_first_copy_still_serves_when_it_is_the_page():
    run = Run()
    typed(run, "ほかのページ", 3, markup=TWICE)
    assert run.layouts()[-1]["glyphs"] == cells(["ほかの", "ページ"])
