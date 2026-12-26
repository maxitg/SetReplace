import os
import random
import signal
import subprocess
import sys
from fractions import Fraction
from pathlib import Path
from unittest.mock import Mock

import pytest
import withCpuLimit


class CgroupFixture:
    def __init__(self, root: Path):
        self.root = root
        self.proc = root / "proc"
        self.proc.mkdir()

    def hierarchy(
        self,
        version: int = 2,
        group: str = "/",
        root: str = "/",
        name: str = "cpu group",
        controllers: str = "cpu,cpuacct",
        source: str | None = None,
    ) -> Path:
        point = self.root / name
        point.mkdir()
        (self.proc / "cgroup").write_text("0::" + group if version == 2 else "3:" + controllers + ":" + group)
        escaped = str(point).replace(" ", r"\040")
        if source is None:
            source = "none" if version == 2 else "cgroup"
        filesystem = f"cgroup2 {source} rw" if version == 2 else f"cgroup {source} rw,{controllers}"
        (self.proc / "mountinfo").write_text(f"30 20 0:1 {root} {escaped} rw shared:1 - {filesystem}\n")
        (point / Path(group).relative_to(root)).mkdir(parents=True, exist_ok=True)
        return point

    @staticmethod
    def v1_quota(directory: Path, quota: int, period: int = 100000) -> None:
        directory.mkdir(parents=True, exist_ok=True)
        (directory / "cpu.cfs_quota_us").write_text(str(quota))
        (directory / "cpu.cfs_period_us").write_text(str(period))


@pytest.fixture
def cgroups(tmp_path: Path) -> CgroupFixture:
    return CgroupFixture(tmp_path)


def test_v2_container_root(cgroups: CgroupFixture) -> None:
    point = cgroups.hierarchy()
    (point / "cpu.max").write_text("200000 100000\n")
    assert withCpuLimit.cpuQuota(cgroups.proc) == 2


@pytest.mark.parametrize("version", [1, 2])
def test_cpu_mount_with_empty_source(cgroups: CgroupFixture, version: int) -> None:
    point = cgroups.hierarchy(version=version, source="")
    if version == 2:
        (point / "cpu.max").write_text("200000 100000")
    else:
        cgroups.v1_quota(point, 200000)
    assert withCpuLimit.cpuQuota(cgroups.proc) == 2


def test_v2_tightest_visible_ancestor(cgroups: CgroupFixture) -> None:
    point = cgroups.hierarchy(group="/parent/job")
    (point / "cpu.max").write_text("max 100000")
    (point / "parent/cpu.max").write_text("150000 100000")
    (point / "parent/job/cpu.max").write_text("400000 100000")
    assert withCpuLimit.cpuQuota(cgroups.proc) == Fraction(3, 2)


def test_v2_bind_mount_and_unlimited_child(cgroups: CgroupFixture) -> None:
    point = cgroups.hierarchy(group="/docker/job/child", root="/docker/job")
    (point / "cpu.max").write_text("50000 100000")
    (point / "child/cpu.max").write_text("max 100000")
    (cgroups.root / "cpu.max").write_text("1000 100000")
    assert withCpuLimit.cpuQuota(cgroups.proc) == Fraction(1, 2)


def test_v1_combined_controller_mount(cgroups: CgroupFixture) -> None:
    point = cgroups.hierarchy(version=1, group="/docker/job", root="/docker")
    cgroups.v1_quota(point, 200000)
    cgroups.v1_quota(point / "job", -1)
    assert withCpuLimit.cpuQuota(cgroups.proc) == 2


def test_v1_child_quota(cgroups: CgroupFixture) -> None:
    point = cgroups.hierarchy(version=1, group="/job", controllers="cpu")
    cgroups.v1_quota(point, -1)
    cgroups.v1_quota(point / "job", 300000, 200000)
    assert withCpuLimit.cpuQuota(cgroups.proc) == Fraction(3, 2)


@pytest.mark.parametrize("v2_first", [False, True])
def test_hybrid_uses_v1_cpu_controller_without_unified_mount(cgroups: CgroupFixture, v2_first: bool) -> None:
    point = cgroups.hierarchy(version=1)
    cgroups.v1_quota(point, 200000)
    cgroup = cgroups.proc / "cgroup"
    groups = [cgroup.read_text(), "0::/unified"]
    cgroup.write_text("\n".join(reversed(groups) if v2_first else groups))
    assert withCpuLimit.cpuQuota(cgroups.proc) == 2


def test_hybrid_still_requires_v1_cpu_mount(cgroups: CgroupFixture) -> None:
    cgroups.hierarchy()
    (cgroups.proc / "cgroup").write_text("3:cpu:/\n0::/")
    with pytest.raises(ValueError, match="Cannot locate"):
        withCpuLimit.cpuQuota(cgroups.proc)


def test_no_cpu_controller(cgroups: CgroupFixture) -> None:
    cgroups.hierarchy(version=1, controllers="cpuacct")
    assert withCpuLimit.cpuQuota(cgroups.proc) is None


@pytest.mark.parametrize("value", [None, "max 100000"])
def test_missing_and_unlimited_quotas(cgroups: CgroupFixture, value: str | None) -> None:
    point = cgroups.hierarchy()
    if value is not None:
        (point / "cpu.max").write_text(value)
    assert withCpuLimit.cpuQuota(cgroups.proc) is None


@pytest.mark.parametrize("value", ["broken", "0 100000", "200000 0", "-1 100000"])
def test_malformed_quota_fails(cgroups: CgroupFixture, value: str) -> None:
    point = cgroups.hierarchy()
    (point / "cpu.max").write_text(value)
    with pytest.raises(ValueError):
        withCpuLimit.cpuQuota(cgroups.proc)


def test_missing_v1_period_fails(cgroups: CgroupFixture) -> None:
    point = cgroups.hierarchy(version=1)
    (point / "cpu.cfs_quota_us").write_text("200000")
    with pytest.raises(FileNotFoundError):
        withCpuLimit.cpuQuota(cgroups.proc)


def test_unrelated_mount_is_not_used(cgroups: CgroupFixture) -> None:
    point = cgroups.hierarchy(group="/job")
    (point / "cpu.max").write_text("200000 100000")
    mountinfo = cgroups.proc / "mountinfo"
    mountinfo.write_text(mountinfo.read_text().replace("0:1 / ", "0:1 /other "))
    with pytest.raises(ValueError, match="Cannot locate"):
        withCpuLimit.cpuQuota(cgroups.proc)


def test_unrelated_mount_with_empty_source_is_ignored(cgroups: CgroupFixture) -> None:
    point = cgroups.hierarchy()
    (point / "cpu.max").write_text("200000 100000")
    mountinfo = cgroups.proc / "mountinfo"
    mountinfo.write_text("31 20 0:2 / /x rw - fuse  rw\n" + mountinfo.read_text())
    assert withCpuLimit.cpuQuota(cgroups.proc) == 2


@pytest.fixture
def affinity(monkeypatch: pytest.MonkeyPatch) -> Mock:
    monkeypatch.setattr(os, "sched_getaffinity", lambda pid: {3, 7, 11}, raising=False)
    setter = Mock()
    monkeypatch.setattr(os, "sched_setaffinity", setter, raising=False)
    return setter


@pytest.mark.parametrize(
    ("quota", "selected"),
    [
        (Fraction(2), [3, 7]),
        (Fraction(5, 2), [3, 7]),
        (Fraction(1, 2), [3]),
        (Fraction(8), [3, 7, 11]),
        (None, [3, 7, 11]),
    ],
)
def test_selection_never_widens_affinity(
    monkeypatch: pytest.MonkeyPatch, affinity: Mock, quota: Fraction | None, selected: list[int]
) -> None:
    monkeypatch.setattr(withCpuLimit, "cpuQuota", lambda: quota)
    choose_offset = Mock(return_value=0)
    monkeypatch.setattr(random.SystemRandom, "randrange", choose_offset)
    withCpuLimit.limitCpus()
    if len(selected) < 3:
        affinity.assert_called_once_with(0, selected)
        choose_offset.assert_called_once_with(3)
    else:
        affinity.assert_not_called()
        choose_offset.assert_not_called()


@pytest.mark.parametrize(("offset", "selected"), [(0, [3, 7]), (1, [7, 11]), (2, [3, 11])])
def test_selection_rotates_within_noncontiguous_affinity(
    monkeypatch: pytest.MonkeyPatch,
    affinity: Mock,
    offset: int,
    selected: list[int],
) -> None:
    monkeypatch.setattr(withCpuLimit, "cpuQuota", lambda: Fraction(2))
    monkeypatch.setattr(random.SystemRandom, "randrange", Mock(return_value=offset))
    withCpuLimit.limitCpus()
    affinity.assert_called_once_with(0, selected)


def test_detection_failure_does_not_run_command(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(sys, "argv", ["withCpuLimit.py", "command"])
    monkeypatch.setattr(withCpuLimit, "limitCpus", Mock(side_effect=ValueError("unreadable quota")))
    execute = Mock()
    monkeypatch.setattr(os, "execvp", execute)
    assert withCpuLimit.main() == 1
    execute.assert_not_called()


@pytest.mark.skipif(not hasattr(os, "sched_getaffinity"), reason="Linux affinity required")
def test_exec_preserves_arguments_environment_and_status() -> None:
    wrapper = str(Path(withCpuLimit.__file__))
    code = "import os,sys; print(repr(sys.argv[1:])); print(os.getenv('CPU_LIMIT_TEST')); sys.exit(23)"
    result = subprocess.run(
        [sys.executable, wrapper, sys.executable, "-c", code, "space here", "$(literal)"],
        env=dict(os.environ, CPU_LIMIT_TEST="inherited"),
        capture_output=True,
        text=True,
    )
    assert result.returncode == 23, result.stderr
    assert "['space here', '$(literal)']" in result.stdout
    assert "inherited" in result.stdout


@pytest.mark.skipif(not hasattr(os, "sched_getaffinity"), reason="Linux affinity required")
def test_child_inherits_existing_narrow_affinity() -> None:
    cpu = max(os.sched_getaffinity(0))
    wrapper = str(Path(withCpuLimit.__file__))
    code = "import os; print(sorted(os.sched_getaffinity(0)))"
    result = subprocess.run(
        [sys.executable, wrapper, sys.executable, "-c", code],
        preexec_fn=lambda: os.sched_setaffinity(0, {cpu}),
        capture_output=True,
        text=True,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.splitlines()[-1] == str([cpu])


@pytest.mark.skipif(not hasattr(os, "sched_getaffinity"), reason="Linux affinity required")
@pytest.mark.parametrize("signal_name", [name for name in ("SIGPIPE", "SIGXFZ", "SIGXFSZ") if hasattr(signal, name)])
def test_exec_restores_python_ignored_signals(signal_name: str) -> None:
    wrapper = str(Path(withCpuLimit.__file__))
    command = ["/bin/sh", "-c", f"ulimit -c 0; kill -{signal_name[3:]} $$; printf survived"]
    direct = subprocess.run(command, capture_output=True, text=True)
    wrapped = subprocess.run([sys.executable, wrapper, *command], capture_output=True, text=True)
    assert direct.returncode == -getattr(signal, signal_name), direct.stderr
    assert wrapped.returncode == direct.returncode, wrapped.stderr
    assert "survived" not in wrapped.stdout


@pytest.mark.skipif(not hasattr(os, "sched_getaffinity"), reason="Linux affinity required")
def test_exec_preserves_other_ignored_signals() -> None:
    wrapper = str(Path(withCpuLimit.__file__))
    result = subprocess.run(
        [sys.executable, wrapper, "/bin/sh", "-c", "kill -USR1 $$; printf survived"],
        preexec_fn=lambda: signal.signal(signal.SIGUSR1, signal.SIG_IGN),
        capture_output=True,
        text=True,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.endswith("survived")
