'use strict';
const $ = (q) => document.querySelector(q),
  $$ = (q) => Array.from(document.querySelectorAll(q));
const e = (t) =>
  String(t ?? '').replace(
    /[&<>"']/g,
    (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c],
  );
const button = (act, txt, cls = '', attrs = '') =>
  `<button type="button" class="${cls}" data-act="${act}" ${attrs}>${txt}</button>`;
const options = (a, v) =>
  a.map((k) => `<option value="${e(k)}" ${k === v ? 'selected' : ''}>${e(k)}</option>`).join('');
const roles = ['将', '马', '炮车'],
  types = ['攻击', '移动', '辅助', '负面', '增兵', '阵势', '手牌', '限制', '待定'];
const labels = {
  name: '牌名',
  role: '职业',
  type: '类型',
  cost: '费用',
  effect: '效果描述',
  side: '阵营',
  detail: '设计说明',
  consume: '消耗',
  enabled: '启用',
  risk: '强度',
  first: '敌策建议战次',
  cap: '叠加上限',
  note: '备注',
  params: '效果参数',
};
const glyphs = {
  desk: 'M3 3h7v7H3zM14 3h7v7h-7zM3 14h7v7H3zM14 14h7v7h-7z',
  mine: 'M12 5H4v15h15v-8M10 14l1-4L19 2l3 3-8 8z',
  queue: 'M9 5h12M9 12h12M9 19h12M3 5h1M3 12h1M3 19h1',
  review: 'M5 6l12-3 4 15-12 3zM10 12l3 2 4-6M3 9l2 11',
  official: 'M3 4h7l2 2 2-2h7v16h-7l-2 1-2-1H3zM12 6v14',
  pool: 'M2 7l10-5 10 5-10 5zM2 12l10 5 10-5M2 17l10 5 10-5',
  history: 'M3 10a9 9 0 1 1 2 8M3 4v6h6M12 6v6l4 2',
  train: 'M3 3h18v18H3zM9 3v18M15 3v18M3 9h18M3 15h18',
  sync: 'M3 10a9 9 0 0 1 16-4l2 3M21 3v6h-6M21 14a9 9 0 0 1-16 4l-2-3M3 21v-6h6',
  changes: 'M4 3h11l5 5v13H4zM8 12h8M8 16h6M14 3v6h6',
  ask: 'M3 4h18v13H9l-5 4v-4H3zM8 9h8M8 13h5',
  archive: 'M3 4h18v5H3zM5 9v11h14V9M10 13h4',
};
const icon = (k) =>
  `<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${glyphs[k]}"/></svg>`;
const pages = {
  desk: ['工作台', '审查新提案、回复问题，验收已实现的卡牌。'],
  mine: ['我的设计', '草稿只保存在本机。提交到开发队列后，可同步给 AI。'],
  queue: ['开发队列', '每次同步后告诉我处理队列。需要你确认的设计会出现在这里。'],
  review: ['备选库', '查看 AI 提出的新卡、正式牌调整及搁置的设计。'],
  official: ['正式库', '已通过的策划数据。调整先生成提案，游戏版本需另行整合。'],
  pool: ['牌池管理', '玩家牌从首战胜利起按职业权重随机抽取，权重为 0 不参与。修改后需重新交付。'],
  changes: ['本次变更', '按牌组、建议或批次审查。初始牌组里的卡与战斗牌共用同一份提案。'],
  train: ['演武场', '九战每张奖励都绑定一条敌策。下方的旧版演武场保留独立选牌模拟。'],
  archive: ['归档', '已入库与否决记录保留在这里，可复制为新设计。'],
  history: ['历史版本', '查看操作记录、本机快照和 GitHub 提交。恢复不会直接推送。'],
};
let sortBy = '',
  asc = true,
  S,
  D,
  pg = 'desk',
  filter = {},
  selected = new Set(),
  focus = '',
  shown = [],
  editing = null,
  hooks = {},
  toastTimer,
  working = false,
  scene = null,
  originalForm = '';
const modal = $('#modal'),
  id = (c) => c.key || c.id,
  title = (c) => c.name || '未命名',
  status = (c) => c.status || (c.enabled ? '启用' : '停用');
const active = () => [...D.changes, ...D.candidates, ...D.submissions];
const questions = (c) => D.questions.filter((q) => q.key === c.key);
const isImpl = (c) => c.implemented && c.side === '玩家' && !c.id.startsWith('__free_');
const nineCard = (c) => (c.key ? S.nine?.pending.includes(c.key) : S.nine?.official.includes(c.id));
const legacyCards = () => S.legacy || [...D.official, ...active()];
const legacyCard = (c) =>
  S.previewKeys?.includes(c.key) ||
  legacyCards().some((x) => !x.previous && x.id === c.id && x.key === c.key && (isImpl(x) || isRule(x)));
const reviewable = (c) => ['待审查', '待验收'].includes(c.status);
// Keep older workshop clones able to validate and pull the same JSON files.
// Tags in review notes describe the proposal, never the trial's rules.
const reviewTags = (c) => c.note?.match(/^【(保留|调整|暂退|在审|新增|宝物转入) · ([^】]+)】/) || [];
const deckOf = (c) => (c.side === '敌策' ? '敌策' : c.params?.牌库 === '状态牌' ? '状态牌' : '战斗牌');
const isStarter = (c, role) => deckOf(c) === '战斗牌' && (c.pool || D.pools[c.id])?.[role]?.[0] > 0;
function facet(c, key) {
  switch (key) {
    case 'status':
      return status(c);
    case 'verdict':
      return reviewTags(c)[1] || '';
    case 'rank':
      return c.side === '敌策' ? c.risk : c.params?.等级 || reviewTags(c)[2];
    case 'family':
      return c.side === '敌策' ? c.params?.分类 || reviewTags(c)[2] || c.type : '';
    case 'type':
      if (filter.deck === '敌策') return facet(c, 'family');
      return deckOf(c) === '状态牌' ? '状态牌' : c.type;
    default:
      return c[key];
  }
}
function offerText(c) {
  if (!reviewTags(c).length) return '';
  if (c.status === '搁置') return '已搁置，不参与九战抽取';
  if (facet(c, 'verdict') === '暂退') return '九战暂不投放，保留原版试演';
  if (c.id.startsWith('__free_')) return '每回合自动生成，不占手牌位';
  if (facet(c, 'rank') === '衍生') return '仅由其他效果生成';
  const pool = c.pool || D.pools[c.id];
  if (!roles.some((r) => pool?.[r]?.[1])) return '不进奖励池';
  if (c.side === '敌策') {
    const rounds = nineCard(c) && S.nineSchedule?.[c.id];
    const cap = c.cap > 1 ? '最多选' + c.cap + '次' : '同名限一次';
    if (!Array.isArray(rounds)) return '建议从第' + (c.first || 1) + '战后投放 · ' + cap;
    if (!rounds.length) return '仅供九战试牌，不会随机出现';
    return '第' + rounds.join('、') + '战后有机会出现 · ' + cap;
  }
  const rule = '与本轮一条敌策固定配对';
  const extra = deckOf(c) === '状态牌' ? ' · 同名唯一' : '';
  return '首战胜利起按职业权重随机抽取 · ' + rule + extra;
}
function matchFacet(c, k, v) {
  if (!v || k === 'q') return true;
  if (k === 'deck') return v === '初始牌组' ? roles.some((r) => isStarter(c, r)) : deckOf(c) === v;
  if (k === 'role' && filter.deck === '初始牌组') return isStarter(c, v);
  return facet(c, k) === v;
}
function starterSummary() {
  const before = new Map(D.official.map((c) => [c.id, c]));
  const after = new Map(before);
  for (const c of active()) if (c.status !== '搁置') after.set(c.id, c);
  const lines = roles.map((role) => {
    const size = (cards) =>
      [...cards.values()].reduce(
        (n, c) => n + (c.enabled && isStarter(c, role) ? (c.pool || D.pools[c.id])[role][0] : 0),
        0,
      );
    const list = [...after.values()]
      .filter((c) => c.enabled && isStarter(c, role))
      .map((c) => {
        const count = (c.pool || D.pools[c.id])[role][0];
        return e(c.name) + (count > 1 ? '×' + count : '');
      });
    return (
      '<div><b>' +
      role +
      '　' +
      size(before) +
      ' → ' +
      size(after) +
      ' 张</b>' +
      (list.join('、') || '空') +
      '</div>'
    );
  });
  return (
    '<div class="deck-summary">' +
    lines.join('') +
    '<small>正式 → 提案，含所有未搁置的设计。免费步单独生成。下表按该职业实际起始牌数筛选，重复牌共用一条提案。</small></div>'
  );
}
function reviewBar(cards) {
  if (!['desk', 'changes', 'review', 'queue'].includes(pg)) return '';
  if (!cards.some((c) => reviewTags(c).length) && !filter.deck) return '';
  const tabs = ['', '初始牌组', '战斗牌', '状态牌', '敌策']
    .map((k) =>
      button(
        'deck',
        (k || '全部') + ' <small>' + cards.filter((c) => matchFacet(c, 'deck', k)).length + '</small>',
        (filter.deck || '') === k ? 'on' : '',
        'data-deck="' + k + '"',
      ),
    )
    .join('');
  return '<div class="deck-tabs">' + tabs + '</div>' + (filter.deck === '初始牌组' ? starterSummary() : '');
}
const nav = (p, f = {}) => {
  pg = p;
  sortBy = '';
  filter = f;
  selected.clear();
  focus = '';
  render();
  window.scrollTo(0, 0);
};
function rows(p = pg) {
  const a = active();
  switch (p) {
    case 'mine':
      return [...D.drafts, ...a.filter((c) => c.source === '我')];
    case 'desk':
      return a
        .filter((c) => reviewable(c) || c.status === '待确认')
        .sort(
          (a, b) =>
            ['待确认', '待验收', '待审查'].indexOf(a.status) -
            ['待确认', '待验收', '待审查'].indexOf(b.status),
        );
    case 'queue':
      return a.filter((c) => !['待审查', '搁置'].includes(c.status));
    case 'review':
      return a.filter((c) => c.source === 'AI' || c.status === '搁置');
    case 'official':
    case 'pool':
      return D.official;
    case 'archive':
      return D.archive;
    default:
      return a;
  }
}
function notify(text) {
  const t = $('#toast');
  t.hidden = false;
  t.textContent = text;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => (t.hidden = true), 4200);
}
function report(err) {
  if (modal.open) {
    $('#err').hidden = false;
    $('#err').textContent = err.message;
    $('#err').scrollIntoView({ block: 'center' });
    return;
  }
  show(
    '操作未完成',
    `<p class="msg warn">${e(err.message)}</p><p>请检查后重试。本机备份可在「历史版本」中查看。</p>`,
    button('close', '知道了', 'primary'),
  );
}
async function request(path, obj) {
  const opt = obj
    ? {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Workshop': S.token },
        body: JSON.stringify({ rev: S.rev, ...obj }),
      }
    : {};
  let r;
  try {
    r = await fetch('/api/' + path, opt);
  } catch {
    throw Error('无法连接本地工坊，请检查启动窗口是否仍在运行。');
  }
  const result = await r.json();
  if (!r.ok) throw Error(result.error || '操作失败');
  return result;
}
function adopt(s) {
  S = s;
  D = s.data;
}
async function edit(payload, message = '已保存到本地', next) {
  const prev = $('.scroll')?.scrollTop;
  adopt(await request('edit', payload));
  modal.close();
  selected.clear();
  if (next) nav(next);
  else {
    render();
    if ($('.scroll')) $('.scroll').scrollTop = prev || 0;
  }
  notify(message);
}
function show(heading, body, foot, wide = false, actions = {}) {
  hooks = actions;
  originalForm = '';
  modal.className = wide ? 'wide' : '';
  modal.innerHTML = `<div class="dtop"><h2>${e(heading)}</h2><i class="grow"></i>${button('close', '✕', 'flat', 'aria-label="关闭"')}</div><div class="dbody">${body}<div class="msg warn" id="err" hidden></div></div><div class="dbottom"><i class="grow"></i>${foot}</div>`;
  if (!modal.open) modal.showModal();
  modal.scrollTop = 0;
}
function close() {
  if (originalForm && $('#editor') && originalForm !== signature() && !confirm('放弃尚未保存的编辑？'))
    return;
  modal.close();
}
modal.addEventListener('cancel', (ev) => {
  ev.preventDefault();
  close();
});
modal.addEventListener('close', () => {
  if (!modal.open) {
    hooks = {};
    originalForm = '';
  }
});
const signature = () =>
  JSON.stringify($$('#editor input,#editor textarea,#editor select').map((x) => [x.value, x.checked]));
const pill = (s) =>
  `<span class="pill ${{ 待审查: 'gold', 待实现: 'blue', 待验收: 'green', 已入库: 'green', 启用: 'green', 待确认: 'red', 退回修改: 'red', 已否决: 'red', 开发中: 'blue' }[s] || ''}">${e(s)}</span>`;
const empty = (t) => `<div class="empty">${e(t)}</div>`;
function chrome() {
  $('#menu').innerHTML = Object.entries(pages)
    .map(([k, [v]]) => {
      let n = rows(k).length,
        section = { desk: '日常协作', review: '卡牌管理', train: '调试与记录' }[k];
      return (
        (section ? `<p>${section}</p>` : '') +
        button(
          'go',
          icon(k) + v + (['mine', 'review', 'queue', 'official'].includes(k) ? `<small>${n}</small>` : ''),
          pg === k ? 'on' : '',
          `data-p="${k}"`,
        )
      );
    })
    .join('');
  const g = S.git;
  $('#crumb').innerHTML = '卡牌工坊　 /　 <b>' + pages[pg][0] + '</b>';
  $('#sync').innerHTML =
    '<i></i>' +
    (!g.ready
      ? '仅本机'
      : g.behind
        ? `远端更新 ${g.behind}`
        : g.dirty.length
          ? `${g.dirty.length} 个文件待提交`
          : g.ahead
            ? '等待推送'
            : '本地无改动');
  $('#sync').className = !g.ready || g.dirty.length || g.ahead || g.behind ? 'att' : '';
  $('#footSync').innerHTML =
    (g.ready ? '⑂ workshop' : '◎ 本地副本') +
    '<small>' +
    e(g.head.slice(0, 8) || '未连接 GitHub') +
    ' · 同步与备份</small>';
}
function render() {
  chrome();
  const [h, sub] = pages[pg];
  const nine = ['desk', 'train'].includes(pg) ? button('nine', '九战试玩', 'primary') : '';
  $('#content').innerHTML =
    `<div class="title"><div><h1>${h}</h1><p class="sub">${sub}</p></div><div class="grow"></div>${pg === 'pool' ? button('poolSave', '保存牌池提案', 'primary') : pg === 'history' ? button('export', '导出备份') : pg === 'train' ? button('run', '启动旧演武场') + nine : button('batch', '批量录入') + button('new', '＋ 新建卡牌', nine ? '' : 'primary') + nine}</div><div id="body"></div>`;
  if (pg === 'pool') return pools();
  if (pg === 'history') return historyView().catch(report);
  if (pg === 'train') return practice();
  const stats = [
    ['review', '待审查'],
    ['queue', '待实现'],
    ['ask', '待确认'],
    ['official', '待验收'],
  ];
  $('#body').innerHTML =
    (pg === 'desk'
      ? '<div class="stats">' +
        stats
          .map(([ic, s]) =>
            button(
              'stat',
              `<i>${icon(ic)}</i><div><span>${s}</span><b>${active().filter((c) => c.status === s).length}</b></div>`,
              filter.status === s ? 'chosen' : '',
              `data-status="${s}"`,
            ),
          )
          .join('') +
        '</div>'
      : '') +
    `<div class="layout"><div class="panel sheet">${reviewBar(rows())}<div class="tools" id="tools"></div><div id="selection"></div><div class="scroll"><table><thead></thead><tbody></tbody></table></div><div class="tablefoot"></div></div><section id="detail" class="panel detail"></section></div>`;
  filters();
  list();
}
function filters() {
  const a = rows().filter((c) => matchFacet(c, 'deck', filter.deck));
  $('#tools').innerHTML =
    `<input id="query" type="search" placeholder="搜索牌名、效果、ID" aria-label="搜索" value="${e(filter.q)}">` +
    Object.entries({
      status: '状态',
      ...(!filter.deck && !$('.deck-tabs') ? { side: '阵营' } : {}),
      role: '职业',
      ...($('.deck-tabs') ? { verdict: '建议', rank: '等级 / 强度' } : {}),
      ...(filter.deck === '敌策' ? { family: '敌策分类' } : { type: '类型' }),
      source: '来源',
      batch: '批次',
    })
      .map(([k, l]) => {
        const vals =
          k === 'role' && filter.deck === '初始牌组'
            ? [...roles]
            : [...new Set(a.map((c) => facet(c, k)).filter(Boolean))];
        if (!vals.includes(filter[k]) && filter[k]) vals.push(filter[k]);
        return vals.length > 1
          ? `<select data-f="${k}" aria-label="${l}"><option value="">${l}</option>${options(vals, filter[k])}</select>`
          : '';
      })
      .join('') +
    button('clear', '重置', 'flat');
  $('#query').oninput = (ev) => {
    filter.q = ev.target.value;
    selected.clear();
    list();
  };
  $$('[data-f]').forEach(
    (x) =>
      (x.onchange = () => {
        filter[x.dataset.f] = x.value;
        selected.clear();
        list();
      }),
  );
}
function list() {
  const q = (filter.q || '').trim().toLowerCase();
  shown = rows().filter(
    (c) =>
      [c.name, c.id, c.effect, c.note, c.detail, c.feedback, c.batch, ...Object.values(c.params || {})]
        .join(' ')
        .toLowerCase()
        .includes(q) && Object.entries(filter).every(([k, v]) => matchFacet(c, k, v)),
  );
  if (!shown.some((c) => id(c) === focus)) focus = shown.length ? id(shown[0]) : '';
  if (sortBy)
    shown.sort((a, b) => {
      const get = (c) => String(facet(c, sortBy) ?? '');
      return get(a).localeCompare(get(b), 'zh-CN', { numeric: true }) * (asc ? 1 : -1);
    });
  const check = !['archive', 'official'].includes(pg);
  $('thead').innerHTML =
    `<tr><th class="compact">${check ? '<input type="checkbox" id="all" aria-label="全选当前可审查记录">' : '#'}</th>${['name', 'role', 'type', 'cost', 'effect', 'status'].map((k) => `<th class="${k === 'type' ? 'optional' : ''}" data-sort="${k}" title="按此列排序">${k === 'cost' ? '气' : labels[k] || '状态'}${sortBy === k ? (asc ? ' ↑' : ' ↓') : ''}</th>`).join('')}</tr>`;
  $('tbody').innerHTML =
    shown
      .map(
        (c, i) => `<tr data-focus="${id(c)}" class="${id(c) === focus ? 'sel' : ''}">
 <td class="compact">${check ? (c.status === '草稿' ? '' : `<input type="checkbox" aria-label="选择 ${e(c.name)}" data-sel="${id(c)}" ${selected.has(id(c)) ? 'checked' : ''}>`) : i + 1}</td>
 <td class="name">${e(title(c))}${c.base && !reviewTags(c).length ? ' <small>改</small>' : ''}${reviewTags(c).length ? '<small class="suggest">' + e([facet(c, 'verdict'), facet(c, 'rank')].filter(Boolean).join(' · ')) + '</small>' : ''}</td><td class="compact">${e(c.role)}</td><td class="optional compact">${e(filter.deck === '敌策' ? facet(c, 'family') : facet(c, 'type'))}</td><td class="compact">${deckOf(c) === '状态牌' ? '—' : (c.cost ?? '—')}</td>
 <td class="effect"><span class="clip" title="${e(c.effect)}">${e(c.effect)}</span></td><td class="compact">${pill(status(c))}</td></tr>`,
      )
      .join('') ||
    `<tr><td colspan="7">${empty(q || Object.values(filter).some(Boolean) ? '没有匹配项，试试重置筛选。' : pg === 'mine' ? '还没有手动设计。点「新建卡牌」或「批量录入」。' : '暂无记录')}</td></tr>`;
  $('.tablefoot').innerHTML =
    `<span>共 ${shown.length} 条</span><span>单击查看　·　双击编辑　·　/ 搜索</span>`;
  $$('[data-sort]').forEach(
    (x) =>
      (x.onclick = () => {
        asc = x.dataset.sort === sortBy ? !asc : true;
        sortBy = x.dataset.sort;
        list();
      }),
  );
  if (check)
    $('#all').onchange = (ev) => {
      $$('[data-sel]').forEach((n) => {
        n.checked = ev.target.checked;
      });
      selection();
    };
  $$('[data-sel]').forEach((n) => (n.onchange = selection));
  document.querySelectorAll('tr[data-focus]').forEach((tr) => {
    tr.onclick = (ev) => {
      if (ev.target.type === 'checkbox') return;
      focus = tr.dataset.focus;
      $$('tr.sel').forEach((t) => t.classList.remove('sel'));
      tr.classList.add('sel');
      detail();
    };
    tr.ondblclick = (ev) => {
      if (ev.target.type !== 'checkbox' && pg !== 'archive') editor(current());
    };
  });
  selection();
  detail();
}
function selection() {
  selected = new Set($$('[data-sel]:checked').map((n) => n.dataset.sel));
  if ($('#all')) {
    $('#all').checked = !!selected.size && selected.size === $$('[data-sel]').length;
    $('#all').indeterminate = selected.size > 0 && !$('#all').checked;
  }
  const found = shown.filter((c) => selected.has(id(c)));
  $('#selection').innerHTML = selected.size
    ? `<div class="selection">已选 ${selected.size} 条<i class="grow"></i>${decisions(found)}${button('unselect', '取消', 'flat')}</div>`
    : '';
}
function decisions(a) {
  return [
    ...(a.every(reviewable) ? ['通过'] : []),
    ...(a.every((c) => c.status === '搁置') ? ['恢复'] : ['搁置']),
    '退回修改',
    '否决',
  ]
    .map((x) =>
      button(
        'decision',
        x,
        x === '通过' ? 'primary' : x === '否决' ? 'danger' : '',
        `data-op="${x}" data-keys="${a.map(id).join(',')}"`,
      ),
    )
    .join('');
}
function current() {
  return shown.find((c) => id(c) === focus);
}
const val = (v) =>
  v == null || v === ''
    ? '—'
    : typeof v === 'boolean'
      ? v
        ? '是'
        : '否'
      : typeof v === 'object'
        ? Object.entries(v)
            .map(([k, t]) => k + ' ' + (Array.isArray(t) ? t.join(' / ') : t))
            .join('、')
        : String(v);
function diff(c, full = false) {
  if (!c.base) return '';
  const changes = Object.entries({ ...labels, pool: '初始 / 权重' })
    .map(([k, l]) => {
      if (!full && k === 'note') return '';
      if (k === 'params' && !Object.keys(c.params || {}).length && !Object.keys(c.base.params || {}).length)
        return '';
      if (k === 'pool' && c.pool && c.basePool) {
        return roles
          .map((r) =>
            c.pool[r].join() === c.basePool[r].join()
              ? ''
              : `<tr><td>${r} · 初始 / 权重</td><td>${c.basePool[r].join(' / ')}</td><td>${c.pool[r].join(' / ')}</td></tr>`,
          )
          .join('');
      }
      const a = val(k === 'pool' ? c.basePool : (c.base[k] ?? { first: 1, cap: 1 }[k])),
        b = val(c[k] ?? { first: 1, cap: 1 }[k]);
      return a === b ? '' : `<tr><td>${l}</td><td>${e(a)}</td><td>${e(b)}</td></tr>`;
    })
    .join('');
  return changes
    ? `<table class="compare"><thead><tr><th>字段</th><th>原版</th><th>提案</th></tr></thead><tbody>${changes}</tbody></table>`
    : '';
}
function detail() {
  const c = current();
  if (!c) {
    $('#detail').innerHTML = empty('选中一张牌查看详情');
    return;
  }
  const closed = pg === 'archive',
    draft = c.status === '草稿',
    neg = c.side === '敌策',
    passive = deckOf(c) === '状态牌',
    meta = [
      c.role,
      facet(c, 'type'),
      passive ? '常驻' : c.risk || (!neg && c.cost != null ? c.cost + ' 气' : ''),
      c.consume ? '消耗' : '',
    ]
      .filter(Boolean)
      .join(' · ');
  const q = questions(c),
    existing = !c.key && D.changes.find((v) => v.id === c.id);
  const dup = D.official.find((x) => x.id !== c.id && (x.name === c.name || x.effect === c.effect));
  const line = (label, text) => (text ? `<h3>${label}</h3><div class="txt">${e(text)}</div>` : '');
  const face = neg
    ? {
        骑兵: '马',
        骑兵增援: '马',
        隔岸炮: '炮',
        增援: '卒',
        抢渡: '卒',
        巡边车: '车',
        象兵: '象',
        守卫: '士',
      }[c.name] || '策'
    : c.role === '炮车'
      ? '炮'
      : c.role === '通用'
        ? '帅'
        : c.role;
  $('#detail').innerHTML =
    `<div class="flex">${pill(status(c))}<i class="grow"></i><small>${c.key ? (c.base ? '修改' : '新增') + ' · ' : ''}${e(c.source)} · ${e(c.side)}</small></div>
 <div class="card ${neg ? 'foe' : ''}"><div class="chess">${face}</div><span class="meta">${e(meta)}</span><h2>${e(title(c))}</h2><p>${e(c.effect || '未填写')}</p></div>
 <p class="hint">${e(c.batch)}　·　${c.implemented ? '已实现' : S.previewKeys?.includes(c.key) ? '可试用 · 尚未入库' : '待开发'}</p><p class="mono">${e(c.id)}</p>
 <div class="actions">${c.status === '待确认' ? button('answer', '回答问题', 'primary') : ''}${closed ? '' : button('edit', existing ? '查看提案' : !c.key ? '提出修改' : draft ? '继续填写' : '编辑', '', existing ? 'data-link="' + existing.key + '"' : '')}${button('copy', '复制新建')}${!closed && !draft && legacyCard(c) ? button('try', '旧版试用') : ''}${!closed && !draft && nineCard(c) ? button('nineCard', '九战试牌', 'primary') : ''}</div>
 ${nineCard(c) && c.consume ? '<p class="msg">九战中不消耗，打出后进入弃牌堆。</p>' : ''}
 ${c.key && !closed && !draft ? '<div class="actions">' + decisions([c]) + '</div>' : ''}${draft ? button('delDraft', '删除草稿', 'danger') : ''}
 ${reviewTags(c).length ? '<div class="msg">' + e(offerText(c)) + '</div>' + line('提案原稿 · 可行性与建议', c.note) : ''}
 ${diff(c)}${line('设计说明', c.detail)}${line('效果参数', Object.keys(c.params || {}).length ? val(c.params) : '')}${!reviewTags(c).length ? line('备注', c.note) : ''}${line('审查意见', c.feedback)}${line('实现记录', c.proof)}
 ${dup ? '<p class="msg warn">与「' + e(dup.name) + '」存在同名或相同效果，请核对。</p>' : ''}
 ${q.map((t) => line('待确认', t.ask) + line('回复', t.answer)).join('')}
 ${existing ? '<p class="msg">已有同一张牌的修改提案。</p>' : ''}
`;
}
function decision(op, keys) {
  const a = active().filter((c) => keys.includes(c.key)),
    n = a.filter((c) => !c.implemented).length;
  const notes = {
    通过: `${n} 张待开发的牌将进入开发队列，${a.length - n} 张已实现的牌将进入正式库。此操作不直接修改游戏代码。`,
    搁置: '暂停处理，可在备选库恢复。',
    否决: '保留否决记录，移出当前队列。',
    恢复: '恢复到待处理列表。',
    退回修改: '修改意见将随卡牌一并交给 AI。',
  };
  show(
    op + ' · ' + a.length + ' 张牌',
    `<p>${a.map((c) => e(title(c))).join('、')}</p><div class="msg">${notes[op]}</div>${a
      .filter((c) => c.base)
      .map((c) => '<h3>' + e(c.name) + '</h3>' + diff(c))
      .join(
        '',
      )}<label class="form">审查意见${op === '退回修改' ? '（必填）' : '（选填）'}<textarea id="feedback" rows="3" maxlength="4000"></textarea></label>`,
    button('close', '取消') + button('ok', '确认' + op, 'primary'),
    false,
    { ok: () => edit({ op, keys, feedback: $('#feedback').value }, '已处理 ' + keys.length + ' 条记录') },
  );
}
function answer() {
  const c = current(),
    q = questions(c).filter((t) => !t.answer);
  show(
    '回答问题 · ' + title(c),
    q
      .map(
        (t, i) =>
          `<label class="form">${i + 1}. ${e(t.ask)}<textarea class="reply" rows="3"></textarea></label>`,
      )
      .join('<br>'),
    button('ok', '保存回复并交回队列', 'primary'),
    false,
    { ok: () => edit({ op: '回答', key: c.key, answers: $$('.reply').map((x) => x.value) }) },
  );
}
const spec = (c) =>
  Object.fromEntries(
    Object.keys(labels)
      .filter((k) => c[k] != null)
      .map((k) => [k, c[k]]),
  );
function editor(card, copy = false) {
  const pending = card && !card.key && !copy && D.changes.find((c) => c.id === card.id);
  const c = pending || card || { role: '通用', side: '玩家', type: '待定', enabled: true };
  const fresh = !card || copy,
    official = !fresh && !c.key,
    draft = c.status === '草稿',
    batch = fresh || official ? '' : c.batch;
  const field = (k, opts = null, cls = '', mode = 'text') => {
    const v = (copy && k === 'name' ? '' : c[k]) ?? { first: 1, cap: 1 }[k] ?? '';
    const input = opts
      ? `<select name="${k}">${options(opts, v)}</select>`
      : mode === 'area'
        ? `<textarea name="${k}" rows="${k === 'effect' ? 3 : 2}" maxlength="4000">${e(v)}</textarea>`
        : mode === 'check'
          ? `<select name="${k}">${options(['是', '否'], v ? '是' : '否')}</select>`
          : `<input name="${k}" value="${e(v)}" type="${mode}" min="${k === 'cost' ? 0 : 1}" max="99" maxlength="60">`;
    return `<label class="form ${cls}">${labels[k]}${k === 'effect' ? ' · 提交必填' : ''}${input}</label>`;
  };
  const body = `<div id="editor">${deckOf(c) === '状态牌' ? '<p class="msg">状态牌每战自动生效。旧版工坊按辅助牌保存，费用填 0，不占手牌。可在下方效果参数里调整等级。</p>' : ''}<div class="fgrid">
 ${field('name', null, 'two')}${field('side', ['玩家', '敌策'])}${field('role', ['通用', ...roles])}
 ${field('type', types)}${field('cost', null, '', 'number')}${field('consume', null, '', 'check')}${field('enabled', null, '', 'check')}
 ${field('effect', null, 'full', 'area')}${field('detail', null, 'two', 'area')}${field('note', null, 'two', 'area')}
 <label class="form">批次<input id="batchname" maxlength="80" placeholder="按时间命名" value="${e(batch)}"></label>${field('risk', ['', '轻', '中', '重'])}${field('first', null, '', 'number')}${field('cap', null, '', 'number')}
 </div><section><details ${c.params && Object.keys(c.params).length ? 'open' : ''}><summary>效果参数　<span class="hint">可逐行填写「参数名=数值」，需要实现后生效</span></summary>
 <textarea id="params" style="width:100%" rows="3" placeholder="基础伤害=1&#10;每次位移加伤=1">${e(
   Object.entries(c.params || {})
     .map((a) => a.join('='))
     .join('\n'),
 )}</textarea></details></section>
 ${!fresh ? '<section><h3>职业牌池</h3>' + poolTable([c], true) + '</section>' : ''}
 <div id="diffLive"></div></div>`;
  const extra = fresh
    ? button('draft', '保存本机草稿')
    : draft
      ? button('draft', '保存草稿')
      : reviewable(c)
        ? button('approve', '保存并通过', 'primary')
        : '';
  const collect = () => {
    const row = {};
    $$('#editor [name]').forEach(
      (x) =>
        (row[x.name] =
          x.type === 'number'
            ? x.value === ''
              ? null
              : Number(x.value)
            : ['consume', 'enabled'].includes(x.name)
              ? x.value === '是'
              : x.value.trim()),
    );
    row.params = Object.fromEntries(
      $('#params')
        .value.split('\n')
        .filter((l) => l.trim())
        .map((l) => {
          const idx = l.indexOf('=');
          if (idx < 1) throw Error('参数请按每行「参数名=数值」填写。');
          return [l.slice(0, idx).trim(), l.slice(idx + 1).trim()];
        }),
    );
    return row;
  };
  async function save(mode) {
    const row = collect(),
      b = $('#batchname').value;
    if (fresh)
      return edit(
        { op: mode === 'draft' ? '存草稿' : '新建', rows: [row], batch: b },
        mode === 'draft' ? '草稿仅保存在本机' : '已加入开发队列，提交修改后可交给 AI',
        'mine',
      );
    const pool = readPool(c.id);
    if (official)
      return edit(
        { op: '提案', items: [{ id: c.id, row, pool }], batch: b || '正式库调整' },
        '已生成修改提案，请审查后通过',
        'desk',
      );
    const op = mode === 'approve' ? '保存并通过' : draft && mode !== 'draft' ? '提交草稿' : '保存';
    await edit({ op, row, key: c.key, pool, batch: b }, '已保存 · ' + op);
  }
  show(
    fresh ? '新建卡牌' : official ? '修改正式牌 · ' + title(c) : '编辑 · ' + title(c),
    body,
    button('close', '取消') +
      button(
        'save',
        official ? '生成修改提案' : fresh || draft ? '加入开发队列' : '保存',
        reviewable(c) && !fresh ? '' : 'primary',
      ) +
      extra,
    true,
    { save: () => save('save'), approve: () => save('approve'), draft: () => save('draft') },
  );
  // Preserve the historical value in JSON, but only show it where it is used.
  const showEdictPacing = () => {
    const enemy = $('#editor [name=side]').value === '敌策';
    $('#editor [name=first]').parentNode.style.display = enemy ? '' : 'none';
  };
  showEdictPacing();
  $('#editor [name=side]').onchange = showEdictPacing;
  const compare = () => {
    showEdictPacing();
    const base = official ? c : c.base;
    if (!base) return;
    try {
      $('#diffLive').innerHTML = diff(
        { ...collect(), base, pool: readPool(c.id), basePool: official ? D.pools[c.id] : c.basePool },
        true,
      );
    } catch {}
  };
  if (!fresh) {
    const base = official ? c : c.base;
    if (base) {
      const reset = (k, node, fn) => {
        const b = document.createElement('button');
        b.type = 'button';
        b.className = 'flat revert';
        b.textContent = '还原';
        b.title = '恢复原值 · ' + val(base[k]);
        b.onclick = (ev) => {
          ev.preventDefault();
          fn();
          compare();
        };
        node.appendChild(b);
      };
      $$('#editor [name]').forEach((x) =>
        reset(x.name, x.parentNode, () => {
          x.value =
            typeof base[x.name] === 'boolean'
              ? val(base[x.name])
              : (base[x.name] ?? { cap: 1, first: 1 }[x.name] ?? '');
        }),
      );
      reset('params', $('#editor summary'), () => {
        $('#params').value = Object.entries(base.params || {})
          .map((v) => v.join('='))
          .join('\n');
      });
      reset('pool', $('#editor section h3'), () => {
        const p = official ? D.pools[c.id] : c.basePool;
        $$('#editor .pools input').forEach((x, i) => (x.value = p[roles[Math.floor(i / 2)]][i % 2]));
      });
    }
    compare();
    $('#editor').oninput = compare;
  }
  originalForm = signature();
}
function poolTable(cs, one = false) {
  return `<table class="pools"><thead><tr><th>牌名</th>${roles.map((r) => `<th>${r} · 初始</th><th>${r} · 权重</th>`).join('')}</tr></thead><tbody>${cs
    .map((c) => {
      const pool = c.pool || D.pools[c.id],
        pending = !one && D.changes.some((v) => v.id === c.id);
      return (
        `<tr data-pool="${c.id}"><td>${e(title(c))} ${pending ? ' · 已有提案' : !c.enabled ? ' · 停用' : ''}</td>` +
        roles
          .map((r, j) =>
            pool[r]
              .map(
                (x, i) =>
                  `<td class="${j === 1 ? 'alt' : ''}"><input type="number" aria-label="${e(c.name)} ${r}${i ? '权重' : '起始牌数'}" data-base="${x}" min="0" max="999" value="${x}" ${pending || c.id.startsWith('__free_') || (!i && c.side === '敌策') ? 'disabled' : ''}></td>`,
              )
              .join(''),
          )
          .join('') +
        '</tr>'
      );
    })
    .join('')}</tbody></table>`;
}
function readPool(key) {
  const nums = $$(`tr[data-pool="${key}"] input`).map((x) => {
    if (x.value === '' || !x.checkValidity()) throw Error('请填写 0 至 999 之间的整数。');
    return +x.value;
  });
  return Object.fromEntries(roles.map((r, i) => [r, nums.slice(i * 2, i * 2 + 2)]));
}
function pools() {
  $('#body').innerHTML =
    '<div class="panel sheet"><div class="tools">每项初始为携带张数，奖励权重为相对值。已有提案的牌请在工作台编辑。<b class="grow"></b><span id="pc">未修改</span></div><div class="scroll">' +
    poolTable(D.official) +
    '</div></div>';
  $$('.pools input').forEach(
    (x) =>
      (x.oninput = () => {
        x.classList.toggle('changed', x.value !== x.dataset.base);
        $('#pc').textContent = '已修改 ' + $$('.pools .changed').length + ' 项';
      }),
  );
}
function poolSave() {
  const items = D.official
    .filter((c) => $(`[data-pool="${c.id}"] .changed`))
    .map((c) => ({ id: c.id, row: spec(c), pool: readPool(c.id) }));
  if (!items.length) throw Error('请先修改牌池。');
  return edit(
    { op: '提案', items, batch: '牌池调整 · ' + new Date().toLocaleDateString() },
    '牌池提案已保存，请审查后通过',
    'desk',
  );
}
async function historyView() {
  const host = $('#body');
  host.innerHTML = '<div class="panel">正在读取版本…</div>';
  const r = await request('versions');
  host.innerHTML = `<div class="twocol"><div class="panel"><h2>工坊操作</h2><p class="sub">最近 500 条，保留决策和牌名。</p>${D.history.map((x) => `<div class="listrow"><div><b>${e(x.action)} · ${x.items.length}</b><p class="txt">${x.items.map(e).join('、')}</p><small>${e(new Date(x.time).toLocaleString())}</small></div></div>`).join('') || empty('暂无操作记录')}</div>
 <div><div class="panel"><h2>Git 提交</h2><p class="sub">读取当前副本的最近 25 次卡牌提交。</p>${r.remote.map((x) => `<div class="listrow"><div class="grow"><p>${e(x.message)}</p><small>${x.sha.slice(0, 8)} · ${e(x.date.slice(0, 10))}</small></div>${button('version', '比较', '', 'data-sha="' + x.sha + '"')}</div>`).join('') || empty('暂无提交')}</div>
 <div class="panel"><h2>本机快照</h2><p class="sub">每次保存前自动备份，保留最近 40 份。含本机草稿。</p>${r.local.map((x) => `<div class="listrow"><div class="grow">${e(x.label)} 前<br><span class="mono">${e(x.file.slice(0, 15))}</span></div>${button('version', '比较', '', 'data-file="' + e(x.file) + '"')}</div>`).join('') || empty('暂无快照')}</div></div></div>`;
}
function download() {
  const file = new Blob([JSON.stringify({ format: 'yixing.workshop.1', data: D }, null, 2)], {
    type: 'application/json',
  });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(file);
  a.download = '弈行-卡牌备份-' + new Date().toISOString().slice(0, 10) + '.json';
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 5000);
}
function changes(from, to) {
  const rec = (d) => [
    ...d.official.map((c) => ({ ...c, pool: d.pools[c.id] })),
    ...d.changes,
    ...d.submissions,
    ...d.candidates,
    ...d.archive,
    ...d.drafts,
  ];
  const index = (d) => new Map(rec(d).map((c) => [id(c), c]));
  const a = index(from),
    b = index(to);
  const changes = [...new Set([...a.keys(), ...b.keys()])].filter(
    (k) => JSON.stringify(a.get(k)) !== JSON.stringify(b.get(k)),
  );
  return (
    changes
      .map((k) => {
        const old = a.get(k),
          cur = b.get(k);
        return `<details class="panel" style="padding:10px"><summary>${e(title(cur || old))}　${old ? pill(status(old)) : '新增'} → ${cur ? pill(status(cur)) : '移除'}</summary>${cur && old ? diff({ ...cur, base: old, basePool: old.pool }, true) : ''}<div class="twocol">${[old, cur].map((v) => `<pre style="white-space:pre-wrap;overflow-wrap:anywhere">${e(v ? JSON.stringify(v, null, 2) : '—')}</pre>`).join('')}</div></details>`;
      })
      .join('') +
      (JSON.stringify(from.questions) !== JSON.stringify(to.questions)
        ? '<p class="msg">问题与回复记录也有变化。</p>'
        : '') || '<p class="msg">卡牌内容一致。</p>'
  );
}
async function preview(src) {
  const p = await request('preview', src);
  if (src.sha === 'HEAD') {
    show(
      '核对本机修改 · 当前 → 上次提交',
      '<p class="msg warn">仅撤回未提交的卡牌内容，保留本机草稿与自动快照。建议先导出备份。此操作不更改远端。</p>' +
        changes(D, p.data),
      button('close', '取消') + button('export', '导出备份') + button('ok', '撤回未提交的卡牌修改', 'danger'),
      true,
      {
        ok: async () => {
          if (!confirm('将卡牌数据还原到本地上次提交？本次未提交修改会从工作区移入本机快照。')) return;
          adopt(await request('discard', { confirmed: p.confirmed }));
          modal.close();
          nav('history');
          notify('已撤回，原内容保存在快照中');
        },
      },
    );
    return;
  }

  show(
    '版本比较 · 当前 → 所选版本',
    '<div class="msg warn">恢复会替换本机卡牌及审查记录，自动创建快照。Git 版本保留本机草稿，导入文件和本机快照包含各自的草稿。不会修改远端提交历史。</div>' +
      changes(D, p.data),
    button('close', '取消') + button('ok', '恢复到本机', 'primary'),
    true,
    {
      ok: async () => {
        if (!confirm('确认将所选版本恢复到当前本机工坊？')) return;
        adopt(await request('restore', { ...src, confirmed: p.confirmed }));
        modal.close();
        nav('history');
        notify('已恢复至本机');
      },
    },
  );
}
async function sync(command, message = '') {
  const r = await request('sync', { command, message });
  adopt(r);
  modal.close();
  render();
  notify(S.git.message);
}
async function push() {
  if (!S.git.ready) return syncPanel();
  const r = await request('preview', { sha: 'HEAD' });
  show(
    '提交到 GitHub · workshop',
    `<label class="form">提交说明<input maxlength="240" id="commitText" value="工坊：${e(D.history[0]?.action || '卡牌调整')} · ${e(new Date().toLocaleDateString())}"></label>
 <div class="msg">这是公开仓库，提交后牌面、备注、批注及回复均可公开查看。仅上传共享卡牌 JSON。本机草稿不上传，游戏分支不变。请核对上次提交 → 本地工作区。已有 ${S.git.ahead} 个提交待推送。</div>${changes(r.data, D)}`,
    button('close', '取消') + button('ok', '确认提交并推送', 'primary'),
    true,
    { ok: () => sync('push', $('#commitText').value) },
  );
}
function syncPanel() {
  const g = S.git;
  show(
    '同步与备份',
    `<h3>JiahuiWangEve / yixing　·　workshop</h3><div class="msg ${!g.ready || g.behind ? 'warn' : ''}">${e(g.message)}</div><p class="mono">${e(S.folder)}</p><p>本地领先 ${g.ahead} 次提交，落后 ${g.behind} 次。变更文件 ${g.dirty.length} 个。</p><p class="txt">${g.dirty.map(e).join('<br>')}</p>
 <div class="actions">${g.ready ? button('check', '检查更新') + button('pull', '获取更新') + button('push', '提交修改', 'primary') + (g.dirty.length ? button('undoLocal', '比较并撤回', 'danger') : '') + (g.behind ? button('remote', '对照远端') : '') : ''}</div>
 <section><h3>本机备份</h3><p class="txt">导出完整 JSON，包括未提交的草稿。导入前会对比当前数据。备份中不含 Git 凭据。</p><div class="actions">${button('export', '导出备份')}${button('import', '导入备份')}<input type="file" id="backup" accept=".json" hidden></div></section>`,
    button('close', '完成'),
  );
  $('#backup').onchange = async (ev) => {
    try {
      const file = ev.target.files[0];
      if (!file) return;
      const x = JSON.parse(await file.text());
      if (x.format !== 'yixing.workshop.1') throw Error('请选择工坊导出的 JSON 文件');
      await preview({ data: x.data });
    } catch (err) {
      report(err);
    }
  };
}
const isRule = (c) => c.side === '敌策' && c.implemented && c.enabled && (!c.key || c.status === '待验收');
const legacyOfficial = () => legacyCards().filter((c) => !c.key);
const trialOverride = () => active().find((c) => c.key === scene?.key && legacyCard(c));
function rulesFor(role) {
  const available = legacyCards()
    .filter((c) => !c.base)
    .filter((c) => isRule(c) && ['通用', role].includes(c.role));
  const variant = trialOverride();
  if (variant?.side !== '敌策' || !['通用', role].includes(variant.role)) return available;
  return [variant, ...available.filter((c) => c.id !== variant.id)];
}
const starters = (role) =>
  legacyOfficial()
    .filter((c) => c.enabled && isImpl(c))
    .flatMap((c) => Array((c.pool || D.pools[c.id])[role][0]).fill(c.id));

function trialScene(c) {
  const role = c.role === '通用' ? '将' : c.role;
  const s = { role, lives: role === '将' ? 5 : 3, energy: 3, hand: [c.id], deck: [], rules: [], key: c.key };
  if (c.id === 'guard' && c.key) s.hand = ['guard', 'straight', 'sword', 'guard'];
  if (c.side !== '敌策') return s;
  if (!c.base && !S.previewKeys?.includes(c.key)) delete s.key;
  s.rules.push(c.id);
  const preset = {
    enemy_017: ['sword', 'sword', 'spear', 'horse', 'straight'],
    enemy_022: ['sword', 'sword', 'spear', 'horse', 'straight', 'life'],
    enemy_024: ['straight', 'straight', 'straight', 'straight'],
    enemy_025: ['straight', 'straight', 'straight'],
    enemy_026: ['life', 'life'],
    enemy_029: ['straight', 'horse', 'straight'],
    enemy_031: ['straight', 'straight', 'straight', 'straight'],
    enemy_032: ['straight', 'straight', 'straight', 'chain_assault', 'spear'],
    enemy_033: ['straight', 'straight', 'straight'],
    enemy_039: ['stake', 'permanent_stake'],
    enemy_040: ['deploy', 'pack'],
    enemy_041: ['deploy', 'stake', 'cannon_shot', 'pack'],
  }[c.id];
  const base = starters(role);
  s.hand = preset || base.slice(0, 4);
  s.deck = preset ? base : base.slice(4);
  if (!s.deck.length) s.deck.push('sword', 'spear');
  if (c.id === 'enemy_018') s.deck = ['sword', ...s.deck];
  if (c.id === 'enemy_021') s.deck = [];
  if (c.id === 'enemy_026') s.lives = 3;
  if (preset) s.energy = 8;
  return s;
}

function rulePanel(name) {
  const all = rulesFor(scene.role);
  const find = (id) => all.find((c) => c.id === id);
  const chosen = scene.rules.map(find);
  const allowed = all.filter((c) => scene.rules.filter((id) => id === c.id).length < (c.cap || 1));
  const sealable = [...new Set([...scene.hand, ...scene.deck])].filter(
    (id) => !['decoy_card', 'treasure_transfer', 'treasure_king_step'].includes(id),
  );
  if (!sealable.includes(scene.seal)) scene.seal = sealable[0];
  return `<section class="trial"><div class="actions"><h3>敌策 · ${chosen.length}</h3>
    <select id="ruleChoice" aria-label="选择敌策">${allowed.map((c) => `<option value="${e(c.id)}">${e(c.name)} · ${e(c.role)}</option>`).join('')}</select>
    ${button('ruleAdd', '＋ 叠加敌策', '', allowed.length ? '' : 'disabled')}${button('awards', '模拟战后选牌')}${chosen.length ? button('ruleClear', '移除全部', 'flat') : ''}</div>
    ${chosen.map((c, i) => `<div class="rline"><b>${e(c?.name || '已失效')}</b><span>${e(c?.effect || '请移除这条敌策')}</span>${button('ruleRm', '移除', 'flat', `data-idx="${i}"`)}</div>`).join('')}
    ${scene.rules.includes('enemy_019') ? `<label class="form">缺页 · 仅封存本场的一张牌，优先封存手牌<select id="seal">${sealable.map((id) => `<option value="${e(id)}" ${id === scene.seal ? 'selected' : ''}>${e(name(id))}</option>`).join('') || '<option>请先添加一张普通牌</option>'}</select></label>` : ''}
    ${scene.rules.includes('c_bb4f35688666') ? '<p class="hint">默认一卒已过河、一卒在河边。搭配「抢渡」时，所有卒会先排到河边。</p>' : ''}
    ${scene.rules.includes('enemy_020') ? '<p class="hint">点击「模拟战后选牌」可检查断简对两组候选数量的影响。</p>' : ''}
    </section>`;
}

function awards() {
  const n = Math.max(1, 3 - scene.rules.filter((id) => id === 'enemy_020').length);
  function draw(pool) {
    const picked = [];
    while (pool.length && picked.length < n) {
      const weights = pool.map((c) => (c.pool || D.pools[c.id])[scene.role][1]);
      let v = Math.random() * weights.reduce((a, b) => a + b, 0);
      const idx = weights.findIndex((w) => (v -= w) < 0);
      picked.push(pool.splice(idx, 1)[0]);
    }
    return picked;
  }
  const eligible = (c) => (c.pool || D.pools[c.id])[scene.role][1] > 0;
  const good = draw(
    legacyOfficial().filter((c) => c.enabled && isImpl(c) && c.role === scene.role && eligible(c)),
  );
  const bad = draw(
    rulesFor(scene.role).filter(
      (c) => isRule(c) && eligible(c) && scene.rules.filter((id) => id === c.id).length < (c.cap || 1),
    ),
  );
  function block(list, title, group) {
    return `<section><h3>${title} · ${list.length} 选 1</h3>${list.map((c) => `<label class="rline"><input type="radio" name="${group}" value="${e(c.id)}"><b>${e(c.name)}</b><span>${e(c.effect)}</span></label>`).join('') || '无可用候选'}</section>`;
  }
  show(
    '旧版演武场 · 模拟战后选牌',
    `<p class="msg">旧版每组最多 ${n} 张${n < 3 ? ' · 断简已生效' : ''}，可跳过或各选一张加入下一次试演。验证固定配对时请打开「九战试玩」。</p>` +
      block(good, '专属牌', 'good') +
      block(bad, '敌策', 'bad'),
    button('close', '跳过') + button('reroll', '重新抽取') + button('pair', '加入试演', 'primary'),
    true,
    {
      reroll: awards,
      pair: () => {
        const a = $('[name=good]:checked')?.value,
          b = $('[name=bad]:checked')?.value;
        if (!a || !b) throw Error('请同时选择一张专属牌和一条敌策，或直接跳过。');
        scene.deck.push(a);
        scene.rules.push(b);
        modal.close();
        practice();
      },
    },
  );
}

function practice() {
  if (!scene) scene = { role: '将', lives: 5, energy: 3, hand: ['sword'], deck: ['spear'], rules: [] };
  const cards = legacyOfficial().filter(isImpl);
  let override = trialOverride();
  if (override?.side === '敌策' && !scene.rules.includes(override.id)) {
    delete scene.key;
    override = undefined;
  }
  if (override?.side === '玩家') cards.unshift(override);
  const list = [...new Set(cards.map((c) => c.id))];
  const name = (i) => cards.find((c) => c.id === i)?.name || i;
  $('#body').innerHTML =
    `<div class="panel"><h2>旧版演武场设置</h2><div class="msg ${S.training.available ? '' : 'warn'}">${e(S.training.message)}</div>
 ${override ? '<p class="msg">试用提案 · ' + e(override.name) + '　' + e(override.effect) + '　仅本场生效，正式库不变。</p>' : ''}
 <div class="fgrid"><label class="form">职业<select id="role">${options(roles, scene.role)}</select></label>
 <label class="form">生命<input type="number" min="1" max="999" id="hp" value="${scene.lives}"></label>
 <label class="form">气<input type="number" min="0" max="999" id="qi" value="${scene.energy}"></label></div>
 ${rulePanel(name)}
 <section><h3>添加已实现的牌</h3><div class="actions"><select id="trainCard">${list.map((i) => `<option value="${i}">${e(name(i))}</option>`).join('')}</select>
 ${button('addHand', '＋ 手牌')}${button('addDeck', '＋ 抽牌堆')}${button('restoreDeck', '载入起始牌')}${button('wipe', '清空')}</div></section>
 ${['hand', 'deck'].map((k, i) => `<section><h3>${i ? '抽牌堆' : '起手'} · ${scene[k].length}</h3><div class="actions">${scene[k].map((v, j) => button('rmCard', e(name(v)) + '　×', '', `data-pile="${k}" data-idx="${j}"`)).join('') || '尚未放牌'}</div></section>`).join('')}
 <section class="hint">点击牌名移除，免费步由游戏自动发放。可在演武场调整棋子、宝物并保存预设。敌策在开始试演时生效。保存的摆棋预设不包含工坊敌策。</section></div>`;
  if ($('#seal')) $('#seal').onchange = (ev) => (scene.seal = ev.target.value);
  $('#role').onchange = (ev) => {
    scene.role = ev.target.value;
    scene.lives = scene.role === '将' ? 5 : 3;
    scene.rules = scene.rules.filter((id) => rulesFor(scene.role).some((c) => c.id === id));
    practice();
  };
  $('#hp').oninput = (ev) => (scene.lives = +ev.target.value);
  $('#qi').oninput = (ev) => (scene.energy = +ev.target.value);
}
function guide() {
  show(
    '使用说明',
    `<h3>1　先检查同步</h3><p class="txt">「获取更新」从独立 workshop 分支快进，网络不可用时仍可在本地工作。两端都有修改时会停止同步，请导出备份后核对两个版本。</p>
 <h3>2　录入与交接</h3><p class="txt">新建时只写效果也可以。选「保存本机草稿」只留在本机，加入开发队列后，还需点「提交修改」并确认推送。成功后在对话中告诉 AI 处理 workshop 队列。回复问题后同样需要提交。</p>
 <h3>3　审查与入库</h3><p class="txt">「通过」让新机制进入待实现。对已有实现的修改或验收通过的牌，系统才会更新工坊正式库。效果文字、消耗规则和参数改变会重新要求实现。游戏源码与发布仍需单独整合。</p>
 <h3>4　试牌与验收</h3><p class="txt">点「九战试玩」体验完整九战，或从卡牌详情点「九战试牌」定向测试。九战使用已交付的牌库，工坊的修改要等下一次交付才会进入游戏。旧演武场可组合旧版敌策、手牌与棋局。双击编辑后选「保存并通过」可直接完成审查。</p>
 <p class="txt">九战从首战胜利起按职业权重随机给出三张不同的玩家牌，稀有度不随关次提高。每张牌固定绑定一条敌策，选牌即接受该敌策。只有回血、删牌或放弃奖励时，才可从三条敌策中任选一条。前三战仅有马卒护将，第三战后选士象，第六战后选车炮。战后按 R 或点「重 Roll」免费重新抽取三组牌，鼠标移到按钮上可查看本战抽样统计。</p>
 <h3>5　快捷操作</h3><p class="txt">双击表格行编辑，按 / 搜索，Esc 关闭。备选库可筛选搁置项。历史版本可以恢复到本机，草稿不随 Git 更新。</p>`,
    button('close', '知道了', 'primary'),
  );
}
const hasPools = () => !!$('#body .pools input.changed');
window.addEventListener('beforeunload', (event) => {
  if (hasPools() || (modal.open && originalForm && originalForm !== signature())) {
    event.preventDefault();
    event.returnValue = true;
  }
});
async function action(act, x) {
  if (modal.open && hooks[act]) return hooks[act]();
  if (['go', 'stat', 'push', 'pull', 'check', 'batch', 'new', 'sync'].includes(act) && hasPools()) {
    if (!confirm('离开会放弃尚未保存的牌池调整，确定继续？')) return;
    pools();
  }
  switch (act) {
    case 'go':
      return nav(x.p);
    case 'deck':
      return nav(pg, { deck: x.deck });
    case 'clear':
      return nav(pg);
    case 'stat':
      return nav(x.status === '待实现' ? 'queue' : 'desk', {
        status: pg === 'desk' && filter.status === x.status ? '' : x.status,
      });
    case 'guide':
      return guide();
    case 'close':
      return close();
    case 'new':
      return editor();
    case 'edit':
      return editor(current());
    case 'copy':
      return editor(current(), true);
    case 'decision':
      return decision(x.op, x.keys.split(','));
    case 'answer':
      return answer();
    case 'unselect':
      selected.clear();
      return list();
    case 'delDraft':
      if (confirm('确定移除本机草稿？')) return edit({ op: '删除草稿', key: current().key });
      break;
    case 'batch':
      return openBatch({
        role: filter.role || '通用',
        submit: async (rows, batch, note) =>
          edit({ op: '新建', rows, batch, note }, '已加入开发队列 ' + rows.length + ' 张', 'mine'),
      });
    case 'poolSave':
      return poolSave();
    case 'sync':
      return syncPanel();
    case 'export':
      return download();
    case 'import':
      return $('#backup').click();
    case 'undoLocal':
      return preview({ sha: 'HEAD' });
    case 'remote': {
      const p = await request('preview', { sha: 'origin/workshop' });
      show('本机 → 上次检查的远端版本', changes(D, p.data), button('close', '关闭'), true);
      return;
    }
    case 'version':
      return preview(x.sha ? { sha: x.sha } : { file: x.file });
    case 'push':
      return push();
    case 'check':
      return sync('check');
    case 'pull':
      if (!S.git.ready) return syncPanel();
      return sync('pull');
    case 'nine':
      return notify((await request('nine', {})).message);
    case 'nineCard':
      return notify((await request('nine', { id: current().id, key: current().key })).message);
    case 'try':
      scene = trialScene(current());
      return nav('train');
    case 'ruleAdd':
      if ($('#ruleChoice').value) scene.rules.push($('#ruleChoice').value);
      return practice();
    case 'ruleClear':
      scene.rules = [];
      return practice();
    case 'ruleRm':
      scene.rules.splice(+x.idx, 1);
      return practice();
    case 'awards':
      return awards();
    case 'addHand':
    case 'addDeck':
      scene[act === 'addHand' ? 'hand' : 'deck'].push($('#trainCard').value);
      return practice();
    case 'wipe':
      scene.hand = [];
      scene.deck = [];
      if (trialOverride()?.side !== '敌策') delete scene.key;
      return practice();
    case 'restoreDeck':
      scene.deck = starters(scene.role);
      return practice();
    case 'rmCard':
      scene[x.pile].splice(+x.idx, 1);
      return practice();
    case 'run':
      return notify((await request('train', { preset: scene, key: scene.key })).message);
  }
}
document.addEventListener('click', async (ev) => {
  const b = ev.target.closest('button[data-act]');
  if (!b || working) return;
  working = true;
  const ds = b.dataset;
  const old = b.innerHTML;
  const t = setTimeout(() => {
    if (b.isConnected) {
      b.disabled = true;
      b.textContent = '正在处理…';
    }
    $('#busy').hidden = false;
  }, 320);
  try {
    await action(ds.act, ds);
  } catch (err) {
    report(err);
  } finally {
    clearTimeout(t);
    $('#busy').hidden = true;
    if (b.isConnected && b.disabled && b.textContent === '正在处理…') {
      b.disabled = false;
      b.innerHTML = old;
    }
    working = false;
  }
});
document.addEventListener('keydown', (ev) => {
  if (
    ev.key === '/' &&
    !$('dialog[open]') &&
    !['INPUT', 'TEXTAREA', 'SELECT'].includes(ev.target.tagName) &&
    $('#query')
  ) {
    ev.preventDefault();
    $('#query').focus();
  }
});
request('state')
  .then((s) => {
    adopt(s);
    render();
  })
  .catch(report);
