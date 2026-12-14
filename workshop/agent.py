"""AI hand-off: inspect submissions or import a reviewed JSON action file."""

import json
import sys
from copy import deepcopy
from pathlib import Path

from catalog import (
    ACTIVE,
    QUEUE,
    Store,
    edit,
    expect,
    fields,
    lookup,
    new_item,
    propose,
    revision,
)


def apply(data, task):
    op = task["op"]
    if op in ("新增", "修改"):
        if op == "新增":
            c = new_item(task["row"], task["batch"], source="AI")
            data["candidates"].insert(0, c)
        else:
            c = propose(data, task["id"], task["batch"], "AI")
            edit(data, c, dict(fields(c), **task["row"]), task.get("pool"))
        if "pool" in task:
            c["pool"] = task["pool"]
        return c
    _, c = lookup(data, task["key"])
    expect(c["status"] in QUEUE and c["status"] != "待确认", "请先等待用户审查或回答")
    if op == "提问":
        questions = task["questions"]
        expect(
            isinstance(questions, list) and questions and all(q.strip() for q in questions),
            "请填写待确认问题",
        )
        data["questions"].extend(dict(key=c["key"], ask=q, answer="") for q in questions)
        c["status"] = "待确认"
    elif op == "开发中":
        c["status"] = "开发中"
    elif op == "交付":
        expect(task["proof"].strip(), "请附实现版本和测试证据")
        if "row" in task:
            c.setdefault("original", fields(c))
            edit(data, c, dict(fields(c), **task["row"]), task.get("pool"))
        c.update(proof=task["proof"], implemented=True, status="待验收")
    else:
        raise ValueError("未知操作")
    return c


def main():
    store = Store(Path(__file__).resolve().parents[1])
    before = store.load()
    if len(sys.argv) == 1:
        queue = [
            dict(c, questions=[q for q in before["questions"] if q["key"] == c["key"]])
            for k in ACTIVE
            for c in before[k]
            if c["status"] in QUEUE
        ]
        print(json.dumps({"rev": revision(before), "queue": queue}, ensure_ascii=False, indent=2))
        return
    payload = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8-sig"))
    expect(payload["rev"] == revision(before), "数据已更新，请重新读取队列")
    after = deepcopy(before)
    touched = [apply(after, task)["key"] for task in payload["actions"]]
    store.save(before, after, "AI 处理", touched)
    print("已更新记录", ", ".join(touched))


if __name__ == "__main__":
    main()
