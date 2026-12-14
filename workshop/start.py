"""Desktop bootstrap. No checkout, reset or pull of an existing worktree."""

from __future__ import annotations

import hashlib
import os
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
REQUIREMENTS = HERE / "requirements.txt"


def check_source() -> None:
    for file in (REQUIREMENTS, HERE / "server.py", ROOT / "cards/official/cards.json"):
        if not file.is_file():
            raise RuntimeError(f"工坊文件缺失，请重新获取完整版本。缺少 {file}")
    if (ROOT / ".git").exists():
        if not shutil.which("git"):
            raise RuntimeError("此文件夹是 Git 工作区。请安装 Git for Windows 后再启动。")
        branch = subprocess.check_output(
            ["git", "-C", str(ROOT), "branch", "--show-current"], timeout=10
        )
        if branch.strip() != b"workshop":
            raise RuntimeError("当前工作区不在 workshop 分支。请把启动器单独复制到空文件夹运行。")
        return
    if any((parent / ".git").exists() for parent in ROOT.parents):
        raise RuntimeError("请先把工坊解压到其他 Git 仓库以外的独立文件夹。")

    marker = HERE / ".local-only"
    print("注意：当前使用解压版，修改只保存在本机，不会同步到 GitHub。")
    print("请保留整个文件夹。安装 Git 后，先从工坊导出备份，再把启动器单独复制到")
    print("空文件夹运行。在新工坊中导入备份、检查差异并提交修改。")
    if not marker.exists():
        if input("确认只在本机编辑？输入 Y 后按回车继续：").strip().upper() != "Y":
            raise RuntimeError("已取消。安装 Git for Windows 后可使用 GitHub 同步。")
        # Never silently change to a fresh clone after Git becomes available.
        marker.write_text("Local-only copy. Export data before migrating.\n", encoding="utf-8")


def prepare_python() -> Path:
    version = f"{sys.executable}|{sys.version_info[:2]}|{sys.platform}".encode()
    stamp = hashlib.sha256(version + REQUIREMENTS.read_bytes()).hexdigest()[:16]
    base = Path(os.environ["LOCALAPPDATA"]) / "Yixing" / "venvs" / stamp
    if any((path / ".git").exists() for path in (base, *base.parents)):
        raise RuntimeError("Python 环境目录位于其他 Git 仓库内，请检查 LOCALAPPDATA。")
    exe = base / ("Scripts/python.exe" if os.name == "nt" else "bin/python")
    if not exe.exists():
        print("正在创建工坊专用 Python 环境…", flush=True)
        subprocess.run([sys.executable, "-I", "-m", "venv", str(base)], check=True, timeout=120)
    ready = base / ".installed"
    check = [str(exe), "-I", "-c", "import fastapi, uvicorn"]
    if (
        not ready.exists()
        or subprocess.run(check, timeout=30, stderr=subprocess.DEVNULL).returncode
    ):
        print("正在安装工坊依赖，首次启动需要联网…", flush=True)
        subprocess.run(
            [
                str(exe),
                "-I",
                "-m",
                "pip",
                "--disable-pip-version-check",
                "install",
                "--no-input",
                "--timeout",
                "25",
                "--retries",
                "2",
                "-r",
                str(REQUIREMENTS),
            ],
            check=True,
            timeout=300,
        )
        subprocess.run(check, check=True, timeout=30)
        ready.touch()
    return exe


def main() -> int:
    check_source()
    exe = prepare_python()
    print(f"当前工作区  {ROOT}\n使用期间请保持此窗口开启。按 Ctrl+C 可停止工坊。", flush=True)
    env = os.environ.copy()
    for key in ("PYTHONPATH", "PYTHONHOME", "PYTHONSAFEPATH"):
        env.pop(key, None)
    env["PYTHONUTF8"] = "1"
    return subprocess.call([str(exe), str(HERE / "server.py")], env=env, cwd=ROOT)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        print("\n已停止工坊。")
    except (OSError, EOFError, RuntimeError, subprocess.SubprocessError) as error:
        print(f"启动失败：{error}", file=sys.stderr)
        if isinstance(error, subprocess.SubprocessError):
            print("请检查 Git、Python、网络和上方错误信息，然后重试。", file=sys.stderr)
        sys.exit(1)
