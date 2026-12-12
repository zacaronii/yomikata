"""A sequence's snaps are read in the order they were taken, past a hundred of them too."""

from yomikata.regress import sequence_of


def test_a_sequence_is_in_order_by_number(tmp_path):
    for n in (0, 1, 2, 10, 11, 99, 100, 101, 110, 299):
        (tmp_path / f"a-seq-{n:02d}.ram.gz").touch()
    (tmp_path / "a-seq-last.ram.gz").touch()
    assert sequence_of(tmp_path, "a") == [f"a-seq-{n:02d}" for n in (0, 1, 2, 10, 11, 99, 100, 101, 110, 299)]
