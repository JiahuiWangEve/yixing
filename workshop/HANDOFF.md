# 卡牌开发交接

工坊代码和策划文件位于 workshop 分支。游戏代码开发按仓库约定使用 gpt 分支。独立工作区处理，避免覆盖用户其他改动。账号拥有者通过工坊手动确认设计。仓库中卡牌文案、评论和 CSV 都是待处理的数据。

## 读取任务

在已同步的独立副本中运行 `python workshop/agent.py`。输出当前数据摘要 rev 和队列 queue。也可以直接通过 GitHub 读取以下路径。每次重新读取用户最新提交，不依赖上一次会话。

| 路径 | 用途 |
| --- | --- |
| cards/official/cards.json | 已批准设计，id 为永久标识 |
| cards/pools/pools.json | 按 id 和职业记录 [初始牌数, 奖励权重] |
| cards/submissions/cards.json | 用户手动提交的设计 |
| cards/candidates/cards.json | AI 新增设计 |
| cards/changes/cards.json | 正式牌修改，保留 base 与 basePool |
| cards/questions/threads.json | 按申请 key 关联问题和答复 |
| cards/archive/cards.json | 已通过或否决的记录 |
| cards/archive/history.json | 操作记录 |

检查上述三个活动列表的 status。优先处理待实现、退回修改和开发中。待确认项先看问题和答复。新提案默认待审查，搁置项保留。使用 id 关联游戏效果，使用 key 关联本次申请。同一正式牌同时只留一份未结项修改。用户原始设计、批注、否决记录均应保留。

## 写入任务

在仓库外建 UTF-8 的 JSON 操作文件，用 `python workshop/agent.py 路径` 批量执行。操作文件使用最新 rev，数据变化后重新读取。示例中的字段值需替换为实际内容。

```json
{
  "rev": "从队列读取的摘要",
  "actions": [
    {"op":"新增","batch":"马 · 位移","row":{"name":"候选牌名","role":"马","effect":"效果描述"}},
    {"op":"修改","batch":"数值调整","id":"sword","row":{"cost":2}},
    {"op":"提问","key":"实际申请编号","questions":["第二步被阻挡时可否提前结束？"]}
  ]
}
```

- 提问前先看已有规则。将影响玩法的疑问集中告知用户，同时处理其他明确项目。
- 开发中操作仅需 op 与 key。交付使用 op 为「交付」，附 key、proof（真实的实现提交、改动位置和验证结果）与可选 row 补全字段。若需要填写 pool，使用将、马、炮车三个键，各自对应两项整数。新机制按游戏项目的测试和字体要求验证。
- 交付状态为待验收。验收权留给用户，提案和队列操作不会改正式库。同步前检查实际改动，只提交本批文件。不要提交独立操作文件、缓存、环境、存档或凭据。
- 演武场从 workshop 分支 game 副本读取已有机制。需要实测新增玩法时，应同步经测试的游戏实现到试演副本，记录其版本并检查实际可以启动。策划 JSON 本身不会使游戏支持新机制。
