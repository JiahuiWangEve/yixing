"""Synchronize the workshop clone only. No shell, resets, force pushes or stashing."""

import json
import os
import re
import subprocess
from pathlib import Path
from threading import RLock

BRANCH = "workshop"
REMOTE = f"refs/remotes/origin/{BRANCH}"
DEST = f"refs/heads/{BRANCH}"
LOCK = RLock()
REPO = "jiahuiwangeve/yixing"


def _git(root, *args, optional=False, online=False, payload=b""):
    root = Path(root)
    if not (root / ".git").exists():
        raise RuntimeError(
            "本目录没有 Git 记录，可继续本地编辑。请用工坊启动器安装独立副本以使用同步。"
        )
    env = {
        k: v
        for k, v in os.environ.items()
        if k not in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR")
    }
    env.update(GIT_TERMINAL_PROMPT="0", LC_ALL="C", GIT_LITERAL_PATHSPECS="1")
    try:
        p = subprocess.run(
            ["git", "-c", "core.quotepath=false", "-c", "submodule.recurse=false", *args],
            cwd=root,
            env=env,
            input=payload,
            capture_output=True,
            timeout=150 if online else 35,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
        )
    except FileNotFoundError:
        raise RuntimeError("未找到 Git，请安装 Git for Windows 后重新启动工坊。") from None
    except (OSError, subprocess.TimeoutExpired):
        raise RuntimeError(
            "Git 未能完成操作，请检查网络及登录窗口，再点「检查更新」确认状态。"
        ) from None
    if not p.returncode:
        return p.stdout.decode("utf-8", "replace").rstrip("\r\n")
    if optional:
        return ""
    # No raw stderr or URLs in API errors (credentials could be embedded).
    error = p.stderr.lower()
    if b"rejected" in error or b"non-fast-forward" in error:
        raise RuntimeError("推送被拒，可能有新提交。请检查更新并核对权限。本地内容仍保留。")
    if online:
        raise RuntimeError(
            "远端操作未确认，请核对网络、GitHub 登录及 workshop 分支权限，再检查更新。"
        )
    raise RuntimeError("Git 操作失败，请检查工坊目录权限、文件占用及 Git 状态。")


def _remote(root):
    urls = [
        _git(root, "remote", "get-url", *opts, "--all", "origin", optional=True)
        for opts in [(), ("--push",)]
    ]
    if not urls[0] or urls[0] != urls[1] or "\n" in urls[0]:
        raise RuntimeError("请为独立工坊副本配置同一个 origin 作为获取和推送地址。")
    url = urls[0].lower().rstrip("/").removesuffix(".git")
    if (
        url
        not in (
            f"https://github.com/{REPO}",
            f"git@github.com:{REPO}",
            f"ssh://git@github.com/{REPO}",
        )
        and not Path(urls[0]).is_absolute()
    ):
        raise RuntimeError("origin 与弈行仓库不符，已停止同步。请核对远端地址。")


def _rows(root):
    raw = _git(root, "status", "--porcelain=v1", "--no-renames", "-z", "-uall")
    return [(s[:2], s[3:]) for s in raw.split("\0") if s]


def _card(name):
    return name.startswith("cards/") and name.endswith(".json")


def _status(root):
    info = dict(branch="", head="", dirty=[], ahead=0, behind=0, ready=False, message="")
    try:
        info["branch"] = _git(root, "branch", "--show-current")
        if info["branch"] != BRANCH:
            raise RuntimeError("同步仅允许在独立的 workshop 分支进行。请用工坊启动器打开。")
        info["head"] = _git(root, "rev-parse", "--verify", "HEAD")
        info["dirty"] = [p for _, p in _rows(root) if _card(p)]
        _remote(root)
        counts = _git(
            root, "rev-list", "--left-right", "--count", f"HEAD...{REMOTE}", optional=True
        )
        if counts:
            info["ahead"], info["behind"] = map(int, counts.split())
        info["ready"] = True
        if info["behind"] and info["ahead"]:
            info["message"] = "两端都有新提交，已暂停自动同步。请保留当前副本，核对并合并两端修改。"
        elif info["behind"]:
            info["message"] = "远端有更新，请先获取更新。"
        elif info["ahead"]:
            info["message"] = "有本地提交尚未同步，请点「提交修改」重试。"
        elif info["dirty"]:
            info["message"] = "卡牌修改已在本地保存，尚未提交。"
        else:
            info["message"] = "本地无待提交卡牌。点击检查更新核对远端。"
    except RuntimeError as err:
        info["message"] = str(err)
    return info


def status(root: Path):
    with LOCK:
        return _status(Path(root))


def _verified(root):
    info = status(root)
    if not info["ready"]:
        raise RuntimeError(info["message"])
    return info


def check(root: Path):
    """Fetch only. Even unsaved work in the browser must not be overwritten."""
    with LOCK:
        _verified(root)
        _git(
            root,
            "fetch",
            "--no-tags",
            "--no-recurse-submodules",
            "origin",
            f"{DEST}:{REMOTE}",
            online=True,
        )
        info = _verified(root)
        if not (info["ahead"] or info["behind"] or info["dirty"]):
            info["message"] = "已核对远端，卡牌与 GitHub 一致。"
        return info


def pull(root: Path, validate=None):
    with LOCK:
        info = check(root)
        if not info["behind"]:
            return info
        if info["ahead"]:
            raise RuntimeError(info["message"])
        if _rows(root):
            raise RuntimeError(
                "本地有未提交内容，已停止更新。请先备份本地修改并对比远端，避免覆盖。"
            )
        target = _git(root, "rev-parse", REMOTE)
        if validate is not None:
            validate(target)
        _git(root, "merge", "--ff-only", "--no-autostash", "--no-overwrite-ignore", target)
        return dict(_verified(root), message="已获取最新版本。如果工坊程序有更新，请重启工坊。")


def _card_commits_only(root, head):
    commits = _git(root, "rev-list", f"{REMOTE}..{head}").splitlines()
    for commit in commits:
        changed = (
            _git(
                root,
                "diff-tree",
                "-r",
                "--no-commit-id",
                "--name-only",
                "--no-renames",
                "-z",
                commit,
            )
            .strip("\0")
            .split("\0")
        )
        if not all(_card(path) for path in changed):
            raise RuntimeError("本地提交中包含非卡牌文件或合并提交，请先核对 Git 历史。")


def push(root: Path, message: str):
    """Commit this batch, or retry a pending push with no additional local edits."""
    with LOCK:
        root = Path(root)
        info = check(root)
        if info["behind"]:
            raise RuntimeError(info["message"] + " 本地修改已保留，没有推送。")
        rows = _rows(root)
        if any(c[0] not in " ?" and (not _card(n) or c[1] != " ") for c, n in rows):
            raise RuntimeError("暂存区有无关或部分暂存的修改，请先处理，工坊不会覆盖。")
        files = [p for _, p in rows if _card(p)]
        if info["ahead"]:
            _card_commits_only(root, info["head"])
        if files:
            for name in files:
                f = root / name
                if f.is_symlink() or "\ufffd" in name:
                    raise RuntimeError("卡牌文件必须是普通 JSON 文件，请检查文件类型和编码。")
                if f.exists():
                    try:
                        json.loads(f.read_text(encoding="utf-8-sig"))
                    except (OSError, ValueError):
                        raise RuntimeError(f"无法读取 {name}，请检查权限和 JSON 格式。") from None
            # Explicit paths exclude all non-card files. Use the user's identity when set.
            cfg = []
            for key, fallback in (("name", "Yixing Workshop"), ("email", "workshop@localhost")):
                if not _git(root, "config", "--get", "user." + key, optional=True):
                    cfg += ["-c", f"user.{key}={fallback}"]
            # Keep long Windows batch submissions outside the command line.
            paths = ("\0".join(files) + "\0").encode("utf-8")
            how = ["--pathspec-from-file=-", "--pathspec-file-nul"]
            _git(root, "add", "-A", *how, payload=paths)
            _git(
                root,
                *cfg,
                "commit",
                "--only",
                "-m",
                message.strip()[:250] or "工坊：更新卡牌设计",
                *how,
                payload=paths,
            )
        elif not info["ahead"]:
            return info
        # Pin the exact commit we reviewed. A racing remote update rejects a normal push.
        head = _verified(root)["head"]
        _card_commits_only(root, head)
        _git(
            root,
            "-c",
            "push.followTags=false",
            "push",
            "--no-recurse-submodules",
            "origin",
            f"{head}:{DEST}",
            online=True,
        )
        return dict(_verified(root), message="卡牌修改已提交到 GitHub 的 workshop 分支。")


def read_revision(root: Path, revision: str, path: str):
    """Read one card file without checking out another revision. Absent files return None."""
    if not isinstance(revision, str) or (
        revision not in ("HEAD", "origin/workshop")
        and not re.fullmatch(r"[a-fA-F0-9]{40}(?:[a-fA-F0-9]{24})?", revision)
    ):
        raise RuntimeError("请选择工坊历史中的提交。")
    if (
        not isinstance(path, str)
        or not _card(path)
        or re.search(r"[\\:\x00-\x1f]", path)
        or any(part in ("", ".", "..") for part in path.split("/"))
    ):
        raise RuntimeError("只允许读取 cards 目录中的卡牌 JSON。")
    with LOCK:
        ref = REMOTE if revision == "origin/workshop" else revision
        commit = _git(root, "rev-parse", "--verify", ref + "^{commit}", optional=True)
        if not commit:
            raise RuntimeError("找不到该版本，请先检查更新。")
        if not _git(root, "ls-tree", "-z", "--name-only", commit, "--", path):
            return None
        raw = _git(root, "cat-file", "blob", f"{commit}:{path}")
        try:
            value = json.loads(raw.removeprefix("\ufeff"))
            if isinstance(value, (dict, list)):
                return value
        except ValueError:
            pass
        raise RuntimeError(f"历史版本的 {path} 不是有效的卡牌对象或列表。")


def log(root: Path, limit=25):
    """Only show commits touching the shared cards directory."""
    with LOCK:
        if not (Path(root) / ".git").exists():
            return []
        limit = min(100, max(0, int(limit)))
        raw = _git(root, "log", "-z", f"-{limit}", "--format=%H%x00%cI%x00%s", "--", "cards/")
        fields = iter(raw.removesuffix("\0").split("\0"))
        return [
            dict(sha=sha, date=date, message=msg) for sha, date, msg in zip(fields, fields, fields)
        ]
