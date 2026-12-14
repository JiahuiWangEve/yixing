"""Card records, optimistic updates and review gates shared by server and agent CLI."""

from __future__ import annotations

import hashlib
import json
import os
import tempfile
from copy import deepcopy
from datetime import datetime, timezone
from pathlib import Path
from typing import Annotated, Literal
from uuid import uuid4

from pydantic import BaseModel, ConfigDict, Field, ValidationError

ROLES = ("将", "马", "炮车")
PATHS = {
    "official": "cards/official/cards.json",
    "pools": "cards/pools/pools.json",
    "candidates": "cards/candidates/cards.json",
    "changes": "cards/changes/cards.json",
    "submissions": "cards/submissions/cards.json",
    "archive": "cards/archive/cards.json",
    "questions": "cards/questions/threads.json",
    "history": "cards/archive/history.json",
    "drafts": ".runtime/drafts.json",
}
ACTIVE = ("submissions", "candidates", "changes")
QUEUE = ("待实现", "开发中", "待确认", "退回修改")
ID = Annotated[str, Field(pattern=r"^[a-zA-Z0-9_-]{1,80}$")]
Number = Annotated[int, Field(ge=0, le=999)]
Short = Annotated[str, Field(max_length=80)]
Text = Annotated[str, Field(max_length=4000)]
Pool = dict[str, Annotated[list[Number], Field(min_length=2, max_length=2)]]


class Record(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True, str_strip_whitespace=True)


class Design(Record):
    name: str = Field(default="", max_length=60)
    effect: Text
    role: Literal["将", "马", "炮车", "通用"] = "通用"
    side: Literal["玩家", "敌策"] = "玩家"
    type: Literal["攻击", "移动", "辅助", "负面", "增兵", "阵势", "限制", "待定", "手牌"] = "待定"
    cost: int | None = Field(default=None, ge=0, le=99)
    risk: Literal["", "轻", "中", "重"] = ""
    consume: bool = False
    enabled: bool = True
    detail: Text = ""
    note: Text = ""
    params: dict[Short, Short] = Field(default_factory=dict)
    first: int = Field(default=1, ge=1, le=99)
    cap: int = Field(default=1, ge=1, le=99)


class Card(Design):
    id: ID
    implemented: bool
    source: Literal["游戏", "AI", "我"]
    batch: Short
    proof: Text = ""


class Item(Card):
    key: ID
    status: Literal[
        "草稿",
        "待审查",
        "待实现",
        "待确认",
        "开发中",
        "退回修改",
        "待验收",
        "搁置",
        "已否决",
        "已入库",
    ]
    pool: Pool
    base: Card | None = None
    basePool: Pool | None = None
    feedback: Text = ""
    original: Design | None = None


class Question(Record):
    key: ID
    ask: Text
    answer: Text = ""


class Event(Record):
    time: str
    action: str
    items: list[str]


class Data(Record):
    official: list[Card]
    pools: dict[ID, Pool]
    candidates: list[Item]
    changes: list[Item]
    submissions: list[Item]
    archive: list[Item]
    questions: list[Question]
    history: list[Event]
    drafts: list[Item]


def expect(ok, error):
    if not ok:
        raise ValueError(error)


def parse(model, value):
    try:
        return model.model_validate(value).model_dump()
    except ValidationError as err:
        e = err.errors()[0]
        raise ValueError(
            "数据格式有误，请检查 " + " / ".join(map(str, e["loc"])) + " (" + e["msg"] + ")"
        ) from None


def verify(data):
    parse(Data, data)
    ids = {c["id"] for c in data["official"]}
    expect(
        len(ids) == len(data["official"]) and set(data["pools"]) == ids, "正式库 ID 重复或牌池缺失"
    )
    for c in data["official"]:
        expect(
            c["implemented"] and c["name"].strip() and c["effect"].strip(),
            "正式牌必须有名称、效果和实现",
        )
    keys = set()
    targets = set()
    for part in (*ACTIVE, "drafts", "archive"):
        for c in data[part]:
            expect(c["key"] not in keys, "申请编号重复")
            keys.add(c["key"])
            if part in ACTIVE:
                expect(
                    c["id"] not in targets and (c["id"] in ids) == bool(c.get("base")),
                    "有重复申请或修改目标不存在",
                )
                targets.add(c["id"])
    for pool in list(data["pools"].values()) + [
        c["pool"] for k in (*ACTIVE, "drafts") for c in data[k]
    ]:
        expect(set(pool) == set(ROLES), "需分别设置将、马、炮车的牌池")
    return data


def code():
    return "c_" + uuid4().hex[:12]


def now():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def revision(data):
    return hashlib.sha256(json.dumps(data, sort_keys=True, ensure_ascii=False).encode()).hexdigest()


def write(path: Path, obj):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(
        "w", dir=path.parent, encoding="utf-8", newline="\n", suffix=".tmp", delete=False
    ) as out:
        try:
            json.dump(obj, out, ensure_ascii=False, indent=2, allow_nan=False)
            out.write("\n")
            out.flush()
            os.fsync(out.fileno())
        except Exception:
            out.close()
            Path(out.name).unlink(missing_ok=True)
            raise
    try:
        os.replace(out.name, path)
    finally:
        Path(out.name).unlink(missing_ok=True)


class Store:
    def __init__(self, root):
        self.root = Path(root).resolve()
        self.pending = self.root / ".runtime/pending.json"
        self.backups = self.root / ".runtime/backups"

    def path(self, key):
        p = self.root / PATHS[key]
        expect(p.resolve() == p, "数据目录存在链接，请检查工坊路径")
        return p

    def load(self):
        if self.pending.exists():
            before = verify(json.loads(self.pending.read_text(encoding="utf-8")))
            for k, v in before.items():
                write(self.path(k), v)
            self.pending.unlink()
        data = {}
        for k in PATHS:
            p = self.path(k)
            data[k] = (
                []
                if k == "drafts" and not p.exists()
                else json.loads(p.read_text(encoding="utf-8-sig"))
            )
        return verify(data)

    def save(self, prev, data, action, items, *, record=True):
        if record and any(data[k] != prev[k] for k in PATHS if k != "drafts"):
            data["history"].insert(0, dict(time=now(), action=action, items=items))
            del data["history"][500:]
        verify(data)
        expect(self.load() == prev, "文件已变化，请刷新后重试")
        if data == prev:
            return data
        stamp = datetime.now().strftime("%Y%m%d-%H%M%S-%f")
        write(self.backups / (stamp + ".json"), {"label": action, "data": prev})
        write(self.pending, prev)
        for k in PATHS:
            if data[k] != prev[k]:
                write(self.path(k), data[k])
        self.pending.unlink()
        for p in sorted(self.backups.glob("*.json"))[:-40]:
            p.unlink(missing_ok=True)
        return data


def pool_for(role):
    return {r: [0, int(role in (r, "通用"))] for r in ROLES}


def fields(row, model=Design):
    return {k: row[k] for k in model.model_fields if k in row}


def lookup(data, key, areas=ACTIVE):
    for group in areas:
        for c in data[group]:
            if c.get("key", c["id"]) == key:
                return group, c
    raise ValueError("找不到这条记录，请刷新后重试")


def new_item(row, batch, source="我", draft=False):
    c = parse(Design, row)
    expect(c["effect"] or draft, "请至少填写效果或灵感描述")
    return dict(
        c,
        id=code(),
        key=code(),
        batch=batch or "我的设计",
        source=source,
        implemented=False,
        pool=pool_for(c["role"]),
        status="草稿" if draft else "待审查" if source == "AI" else "待实现",
    )


def propose(data, target, batch, source):
    _, original = lookup(data, target, ["official"])
    expect(
        not any(row["id"] == target for row in data["changes"]),
        "此牌已有修改提案，请先审查原提案。",
    )
    item = dict(
        original,
        base=deepcopy(original),
        basePool=deepcopy(data["pools"][target]),
        pool=deepcopy(data["pools"][target]),
        key=code(),
        status="待审查",
        batch=batch or "正式库调整",
        source=source,
    )
    data["changes"].insert(0, item)
    return item


def edit(data, item, row, pool=None):
    updated = parse(Design, row)
    expect(updated["effect"] or item["status"] == "草稿", "效果描述不能为空")
    if item["source"] == "AI" and not item.get("original"):
        item["original"] = fields(item)
    # A wording change may imply new logic. Only an implementation report can re-enable it.
    if any(
        updated[k] != item.get(k, default)
        for k, default in (
            ("effect", ""),
            ("params", {}),
            ("consume", False),
            ("side", "玩家"),
            ("type", "待定"),
            ("detail", ""),
        )
    ):
        item.update(implemented=False, proof="")
        if item["status"] in ("待验收", "开发中"):
            item["status"] = "待实现"
    if pool is not None:
        item["pool"] = pool
    elif item["role"] != updated["role"] and item["pool"] == pool_for(item["role"]):
        item["pool"] = pool_for(updated["role"])
    item.update(updated)


def review(data, group, item, action, feedback):
    if feedback:
        item["feedback"] = feedback
    if action == "通过":
        expect(item["status"] in ("待审查", "待验收"), "只能通过待审查或待验收的卡牌")
        expect(
            not any(q["key"] == item["key"] and not q["answer"] for q in data["questions"]),
            "请先回答待确认问题",
        )
        if not item["implemented"]:
            item["status"] = "待实现"
            return
        expect(
            item["name"].strip()
            and item["type"] != "待定"
            and (item["cost"] is not None or item["side"] == "敌策"),
            "入库前需补齐牌名、类型及费用",
        )
        expect(
            not any(c["name"] == item["name"] and c["id"] != item["id"] for c in data["official"]),
            "已有同名正式牌，请先核对",
        )
        if item.get("base"):
            _, old = lookup(data, item["id"], ["official"])
            expect(
                item["base"] == old and item["basePool"] == data["pools"][item["id"]],
                "正式版本已变化，需重新比对",
            )
            old.update(fields(item, Card))
        else:
            expect(item.get("proof"), "缺少实现说明")
            data["official"].append(fields(item, Card))
        data["pools"][item["id"]] = deepcopy(item["pool"])
        item["status"] = "已入库"
    elif action == "否决":
        item["status"] = "已否决"
    elif action == "搁置":
        item["status"] = "搁置"
        return
    elif action == "恢复":
        expect(item["status"] == "搁置", "只能恢复搁置项")
        pending = any(q["key"] == item["key"] and not q["answer"] for q in data["questions"])
        item["status"] = (
            "待确认"
            if pending
            else "待审查"
            if item["implemented"] or item["source"] == "AI"
            else "待实现"
        )
        return
    elif action == "退回修改":
        expect(feedback.strip(), "请填写退回意见")
        expect(
            not any(q["key"] == item["key"] and not q["answer"] for q in data["questions"]),
            "请先回答待确认问题，再退回修改",
        )
        item.update(status=action, implemented=False, proof="")
        return
    else:
        raise ValueError("不支持的审查操作")
    data[group].remove(item)
    data["archive"].insert(0, item)


def mutate(data, req):
    op = req["op"]
    batch = req.get("batch", "").strip() or datetime.now().strftime("手动录入 · %m%d-%H%M")
    keys = req.get("keys", [])
    feedback = req.get("feedback", "").strip()
    touched = []
    if op in ("新建", "存草稿"):
        expect(1 <= len(req["rows"]) <= 200, "一次录入 1 至 200 条")
        for spec in req["rows"]:
            if req.get("note"):
                spec = dict(spec, note=req["note"])
            item = new_item(spec, batch, draft=op == "存草稿")
            data["drafts" if op == "存草稿" else "submissions"].insert(0, item)
            touched.append(item)
    elif op == "提案":
        for v in req["items"]:
            item = propose(data, v["id"], batch, "我")
            edit(data, item, v["row"], v.get("pool"))
            touched.append(item)
            if req.get("approve"):
                review(data, "changes", item, "通过", feedback)
    elif op in ("保存", "提交草稿", "删除草稿", "保存并通过"):
        group, item = lookup(data, req["key"], (*ACTIVE, "drafts"))
        if op == "删除草稿":
            expect(group == "drafts", "只能删除草稿")
            data[group].remove(item)
        else:
            edit(data, item, req["row"], req.get("pool"))
            if req.get("batch"):
                item["batch"] = req["batch"].strip()
            if op == "提交草稿":
                expect(group == "drafts" and item["effect"], "请先填写草稿效果")
                data["drafts"].remove(item)
                item["status"] = "待实现"
                data["submissions"].insert(0, item)
            elif op == "保存并通过" and item["status"] != "待实现":
                review(data, group, item, "通过", feedback)
        touched.append(item)
    elif op == "回答":
        _, item = lookup(data, req["key"])
        expect(item["status"] == "待确认", "请刷新确认最新问题")
        pending = [q for q in data["questions"] if q["key"] == item["key"] and not q["answer"]]
        expect(len(pending) == len(req["answers"]) and pending, "问题数量发生变化")
        for q, a in zip(pending, req["answers"]):
            q["answer"] = a.strip()
            expect(q["answer"], "请完整回答问题")
        item["status"] = "待实现"
        touched.append(item)
    else:
        for key in dict.fromkeys(keys):
            group, item = lookup(data, key)
            review(data, group, item, op, feedback)
            touched.append(item)
    expect(touched, "请先选择卡牌")
    return [c["name"] or c["effect"][:24] or "未命名草稿" for c in touched]
