"""Mother 2's script: when every line of the texts said has left the window, the layout closes, even if one
character of a row now there (a ◆ at its start) is the same as theirs. The lines are made up."""

from test_script_mother2_layout import Game


def test_a_layout_closes_when_its_rows_left_though_a_mark_stays():
    g = Game()
    g.show("◆はれ").run()
    said, layouts = g.show("◆あめ").run(1)                  # another row in its place: only the ◆ is the same
    assert said == [] and len(layouts) == 1 and not layouts[0].get("glyphs")
