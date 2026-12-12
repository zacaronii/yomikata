"""tools/scripts/regress-job.sh, the nightly job: run here with a local repository as the catalog's, and stand-ins for
docker and Unraid's notifier. Every end but a clean one notifies, and the clone's owner doesn't stop its git."""
import os
import shutil
import subprocess
from pathlib import Path

import pytest

pytestmark = pytest.mark.skipif(not (shutil.which("bash") and shutil.which("git")), reason="needs bash and git")
JOB = Path(__file__).resolve().parents[1] / "scripts" / "regress-job.sh"


def git(*args, cwd):
    subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.invalid", *args], cwd=cwd, check=True,
                   capture_output=True)


@pytest.fixture
def job(tmp_path):
    origin, bin_, scratch, home = (tmp_path / n for n in ("origin", "bin", "scratch", "home"))
    for folder in (origin, bin_, scratch / "regress", home):
        folder.mkdir(parents=True)
    git("init", "-q", "-b", "main", cwd=origin)
    (origin / "a").write_text("1")
    git("add", "a", cwd=origin)
    git("commit", "-qm", "one", cwd=origin)
    told = tmp_path / "told"

    def stub(name, body):
        (bin_ / name).write_text("#!/bin/bash\n" + body)
        (bin_ / name).chmod(0o755)
    stub("notify", f'printf "%s\\n" "$*" >> "{told}"\n')

    def run(status=0, summary="", error="", **env):
        wrote = f'printf "%s" "{summary}" > "{scratch}/regress/summary.txt"\n' if summary else ""
        stub("docker", f'[ "$1" = run ] || exit 0\n{wrote}echo "{error}" >&2\nexit {status}\n')
        told.unlink(missing_ok=True)
        done = subprocess.run(["bash", str(JOB)], capture_output=True, text=True, env={
            "PATH": f"{bin_}:{os.environ['PATH']}", "HOME": str(home), "YOMIKATA_CATALOG": str(tmp_path / "catalog"),
            "YOMIKATA_SCRATCH": str(scratch), "YOMIKATA_REPO": str(origin), "YOMIKATA_NOTIFY": str(bin_ / "notify"),
            "GIT_CONFIG_NOSYSTEM": "1", **env})
        return done.returncode, told.read_text() if told.exists() else ""
    run.tmp, run.origin, run.home = tmp_path, origin, home
    return run


def test_a_clean_night_is_silent(job):
    assert job() == (0, "") and job() == (0, "")            # the clone, then the pull


def test_a_fall_is_told_with_its_summary(job):
    status, told = job(1, summary="2 bar screens fell of 9")
    assert status == 1 and "bar screens fell" in told and "2 bar screens fell of 9" in told
    assert "didn't run" not in told


def test_a_clone_owned_by_another_is_pulled_and_no_configuration_is_written(job):
    assert job() == (0, "")
    (job.origin / "a").write_text("2")
    git("commit", "-qam", "two", cwd=job.origin)
    other = {"GIT_TEST_ASSUME_DIFFERENT_OWNER": "1"}         # git's own way to test what it refuses
    refused = subprocess.run(["git", "-C", str(job.tmp / "catalog"), "status"], capture_output=True, text=True,
                             env={**os.environ, "HOME": str(job.home), "GIT_CONFIG_NOSYSTEM": "1", **other})
    assert refused.returncode and "dubious ownership" in refused.stderr
    # The origin is another's too, for this test's git alone: a real one is reached over the network.
    git("config", "remote.origin.uploadpack", "env -u GIT_TEST_ASSUME_DIFFERENT_OWNER git-upload-pack",
        cwd=job.tmp / "catalog")
    assert job(**other) == (0, "")
    assert (job.tmp / "catalog" / "a").read_text() == "2" and not list(job.home.iterdir())


def test_a_catalog_that_cannot_be_brought_up_to_date_is_told(job):
    job()
    shutil.rmtree(job.origin)
    status, told = job()
    assert status == 2 and "the check didn't run" in told and "bringing the catalog up to date failed (status 2)" in told


@pytest.mark.parametrize("status", [1, 2, 125])
def test_any_other_end_is_told_with_its_reason(job, status):
    """1 without a summary is a crash, not a fall."""
    got, told = job(status, error="the reader library is missing")
    assert got == status and "the check didn't run" in told
    assert f"(status {status}): the reader library is missing" in told and "fell" not in told


def test_last_nights_summary_is_not_taken_for_tonights(job):
    job(1, summary="2 bar screens fell of 9")
    assert "didn't run" in job(1, error="crashed")[1]
