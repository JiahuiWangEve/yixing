"""Loopback-only desktop server. No user-authored string is executed."""

from __future__ import annotations

import json
import re
import secrets
import sys
import threading
import webbrowser
from contextlib import asynccontextmanager
from copy import deepcopy
from pathlib import Path

import sync_repo
import training
import trial_rules
import uvicorn
from catalog import ACTIVE, PATHS, Store, expect, lookup, mutate, revision, verify
from fastapi import FastAPI, Request
from fastapi.concurrency import run_in_threadpool
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles

HERE = Path(__file__).resolve().parent
PORT = 8765
URL = f"http://127.0.0.1:{PORT}"


class Stale(Exception):
    pass


def app_for(root, open_browser=False):
    repo = Store(root)
    token = secrets.token_hex(24)
    lock = threading.RLock()

    @asynccontextmanager
    async def lifespan(app):
        if open_browser:
            threading.Timer(0.9, lambda: webbrowser.open(URL)).start()
        yield

    app = FastAPI(docs_url=None, redoc_url=None, openapi_url=None, lifespan=lifespan)

    def state(data, git=None):
        return dict(
            data=data,
            rev=revision(data),
            git=git or sync_repo.status(root),
            token=token,
            training=training.info(root),
            previewKeys=[
                c["key"] for group in ACTIVE for c in data[group] if trial_rules.prototype(c)
            ],
            folder=str(root),
        )

    def backup_list():
        items = []
        for p in sorted(repo.backups.glob("*.json"), reverse=True)[:40]:
            items.append(
                dict(file=p.stem, label=json.loads(p.read_text(encoding="utf-8"))["label"])
            )
        return items

    def snapshot(payload, current):
        if "file" in payload:
            file = payload["file"]
            expect(re.fullmatch(r"\d{8}-\d{6}-\d{6}", file), "没有找到备份")
            return verify(
                json.loads((repo.backups / (file + ".json")).read_text(encoding="utf-8"))["data"]
            )
        if "sha" in payload:
            data = {
                k: sync_repo.read_revision(root, payload["sha"], v)
                for k, v in PATHS.items()
                if k != "drafts"
            }
            data["drafts"] = current["drafts"]
            return verify(data)
        return verify(payload["data"])

    def handle(path, req):
        with lock:
            if path == "versions":
                return dict(local=backup_list(), remote=sync_repo.log(root))
            data = repo.load()
            if path == "state":
                return state(data)
            if req.get("rev") != revision(data):
                raise Stale("数据已在其他窗口变化。请先复制未保存的内容，再刷新页面。")
            if path == "edit":
                result = deepcopy(data)
                titles = mutate(result, req)
                return state(repo.save(data, result, req["op"], titles))
            if path == "preview":
                return snapshot(req, data)
            if path == "discard":
                target = snapshot({"sha": "HEAD"}, data)
                expect(revision(target) == req["confirmed"], "本地提交已变化，请重新确认")
                return state(repo.save(data, target, "撤回本地未提交修改", [], record=False))
            if path == "restore":
                target = snapshot(req, data)
                expect(revision(target) == req["confirmed"], "预览已变化，请重新确认")
                return state(repo.save(data, target, "恢复备份", ["整库恢复"]))
            if path == "sync":
                command = req["command"]
                if command == "push":
                    status = sync_repo.status(root)
                    expect(
                        set(status["dirty"]).issubset(set(PATHS.values())),
                        "发现未知的卡牌文件，请先核对后再提交。",
                    )
                    info = sync_repo.push(root, req["message"])
                elif command == "pull":
                    info = sync_repo.pull(root, lambda sha: snapshot({"sha": sha}, data))
                elif command == "check":
                    info = sync_repo.check(root)
                else:
                    raise ValueError("未知同步操作")
                return state(repo.load(), info)
            if path == "train":
                items = data["official"][:]
                items.extend(
                    c
                    for group in ACTIVE
                    for c in data[group]
                    if c["status"] == "待验收" and c["side"] == "敌策" and not c.get("base")
                )
                if req.get("key"):
                    _, override = lookup(data, req["key"])
                    if trial_rules.prototype(override):
                        # Only the trial can exercise the pending design. No catalog status change.
                        override = dict(override, implemented=True)
                    expect(
                        override["implemented"]
                        and (
                            override["side"] == "玩家"
                            or (
                                override["id"] in req["preset"].get("rules", [])
                                and (
                                    trial_rules.prototype(override)
                                    or override["status"] == "待验收"
                                )
                            )
                        ),
                        "此牌尚无可试玩的实现",
                    )
                    items.append(override)
                return training.launch(root, req["preset"], items)
            raise ValueError("找不到操作")

    @app.middleware("http")
    async def protect(request: Request, call_next):
        if request.headers.get("host") != URL[7:] or request.headers.get("origin", URL) != URL:
            return JSONResponse({"error": "只允许本机访问。"}, 403)
        if request.method == "POST":
            if (
                request.headers.get("x-workshop") != token
                or request.headers.get("content-type") != "application/json"
            ):
                return JSONResponse({"error": "工坊已重启，请刷新页面。"}, 403)
            if (
                not request.headers.get("content-length", "").isdigit()
                or int(request.headers["content-length"]) > 32_000_000
            ):
                return JSONResponse({"error": "单次请求上限 32 MB"}, 413)
        response = await call_next(request)
        response.headers.update(
            {
                "Cache-Control": "no-store",
                "X-Content-Type-Options": "nosniff",
                "Content-Security-Policy": "default-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; frame-ancestors 'none'; object-src 'none'; base-uri 'none'; form-action 'self'",
            }
        )
        return response

    @app.api_route("/api/{action}", methods=["GET", "POST"])
    async def api(action: str, request: Request):
        try:
            if request.method == "GET":
                expect(action in ("state", "versions"), "请使用工坊按钮提交操作")
                body = {}
            else:
                body = await request.json()
                expect(isinstance(body, dict), "请求必须是对象")
            value = await run_in_threadpool(handle, action, body)
            if action == "preview":
                return {"data": value, "confirmed": revision(value)}
            return JSONResponse(value)
        except Stale as error:
            return JSONResponse({"error": str(error)}, 409)
        except (ValueError, RuntimeError, OSError) as error:
            return JSONResponse({"error": str(error)}, 400)
        except (KeyError, AttributeError, TypeError, IndexError):
            return JSONResponse({"error": "内容不完整，请检查输入字段或数据版本。"}, 400)

    @app.get("/")
    def home():
        return FileResponse(HERE / "static/index.html")

    app.mount("/static", StaticFiles(directory=HERE / "static"))
    return app


if __name__ == "__main__":
    root = HERE.parent
    if (root / ".git").exists() and sync_repo.status(root)["branch"] != "workshop":
        sys.exit("请使用独立的 workshop 分支副本。")
    print("弈行 · 卡牌工坊  " + URL, flush=True)
    uvicorn.run(
        app_for(root, "--no-browser" not in sys.argv),
        host="127.0.0.1",
        port=PORT,
        proxy_headers=False,
        access_log=False,
    )
