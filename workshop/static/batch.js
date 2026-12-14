/* Desktop batch entry. Clipboard and CSV content is only assigned to form values. */
(() => {
  'use strict';
  const limit = 200;
  const keys = ['name', 'role', 'cost', 'effect', 'side', 'type'];
  const labels = ['牌名', '职业', '费用', '效果描述', '阵营', '类型'];
  const options = {
    role: ['通用', '将', '马', '炮车'],
    side: ['玩家', '敌策'],
    type: ['待定', '攻击', '移动', '辅助', '增兵', '阵势', '限制'],
  };
  const aliases = new Map([
    ...labels.map((v, i) => [v, keys[i]]),
    ...keys.map((k) => [k, k]),
    ['名称', 'name'],
    ['卡牌名称', 'name'],
    ['卡名', 'name'],
    ['所属职业', 'role'],
    ['适用职业', 'role'],
    ['耗气', 'cost'],
    ['气', 'cost'],
    ['消耗气', 'cost'],
    ['效果', 'effect'],
    ['描述', 'effect'],
    ['卡牌效果', 'effect'],
    ['卡牌类型', 'type'],
  ]);
  const rename = {
    role: new Map([
      ['帅', '将'],
      ['炮', '炮车'],
      ['公共', '通用'],
    ]),
    side: new Map([
      ['正面', '玩家'],
      ['正面牌', '玩家'],
      ['负面', '敌策'],
      ['负面牌', '敌策'],
    ]),
    type: new Map([
      ['术', '辅助'],
      ['攻', '攻击'],
      ['移', '移动'],
    ]),
  };

  // Ignore quoted separators when identifying the first record's delimiter.
  function separator(text) {
    let quoted = false,
      first = '';
    for (const c of text) {
      if (c === '"') quoted = !quoted;
      if (quoted) continue;
      if (c === '\t') return c;
      if (c === '\n') break;
      if ((c === ',' || c === ';') && !first) first = c;
    }
    return first || ',';
  }

  function table(text) {
    if (text.length > 2000000) throw Error('内容超过 2 MB，请分批导入。');
    text = text
      .replace(/^\uFEFF/, '')
      .replace(/\r\n?/g, '\n')
      .replace(/^\n+/, '');
    const delim = separator(text);
    const data = [];
    let row = [],
      value = '',
      quoted = false,
      closed = false;
    for (let i = 0; i <= text.length; i++) {
      const c = i < text.length ? text[i] : '\n';
      if (quoted) {
        if (c !== '"') value += c;
        else if (text[i + 1] === '"') {
          value += '"';
          i++;
        } else {
          quoted = false;
          closed = true;
        }
      } else if (c === delim || c === '\n') {
        row.push(value.trim());
        if (row.length > 128) throw Error('列数过多，请检查文件分隔符和双引号。');
        value = '';
        closed = false;
        if (c === '\n') {
          if (row.some(Boolean)) data.push(row);
          if (data.length > limit + 1) throw Error('每批最多 ' + limit + ' 张，请分批导入。');
          row = [];
        }
      } else if (closed) {
        if (c.trim()) throw Error('第 ' + (data.length + 1) + ' 行引号后有其他内容，请检查分隔符。');
      } else if (c === '"' && value === '') quoted = true;
      else value += c;
    }
    if (quoted) throw Error('双引号未闭合，请检查最后一条记录。');
    if (!data.length) throw Error('没有找到可导入的卡牌。');
    return data;
  }

  function readRows(text, defaults) {
    const data = table(text);
    const header = data[0].map((v) => aliases.get(v.toLowerCase().replace(/[*＊]/g, '').trim()));
    const titled = header.includes('effect') && (header.filter(Boolean).length >= 2 || header.length === 1);
    const mapping = titled ? header : data.every((row) => row.length === 1) ? ['effect'] : keys;
    if (titled) {
      const columns = header.filter(Boolean);
      if (new Set(columns).size !== columns.length) throw Error('表头有重复列，请合并后再试。');
      const unsupported = data[0].filter((v, i) => v && !header[i]);
      if (unsupported.length) throw Error('暂不支持这些列，请移除后重试　' + unsupported.join('、'));
      data.shift();
    }
    if (!data.length) throw Error('只有表头，请补充卡牌。');
    return data.map((fields, i) => {
      const r = { ...defaults };
      fields.forEach((v, j) => {
        if (!v) return;
        const key = mapping[j];
        const at = '导入的第 ' + (i + 1) + ' 张牌';
        if (!key) throw Error(at + '有未对应的列，请检查列数、逗号或引号。');
        if (/^(?:—|–|-|待定)$/.test(v) && ['name', 'cost', 'role'].includes(key)) return;
        if (key === 'role' && v.endsWith('负面')) {
          r.side = '敌策';
          v = v.replace(/负面$/, '') || '通用';
        }
        if (key === 'cost') v = v.replace(/\s*(?:气|费)$/, '');
        r[key] = rename[key]?.get(v) ?? v;
        if (options[key] && !options[key].includes(r[key])) {
          throw Error(
            at +
              '的' +
              labels[keys.indexOf(key)] +
              '“' +
              v +
              '”无法识别。可用值为 ' +
              options[key].join('、'),
          );
        }
      });
      return r;
    });
  }

  const css = `
    #yx-batch{width:min(1140px,96vw);height:min(740px,94vh);max-width:96vw;max-height:94vh;inset:0;position:fixed;overflow:hidden;padding:0;border:1px solid #deddd3;border-radius:12px;margin:auto;background:#faf9f4;color:#213b34;font:14px/1.5 "Microsoft Yahei",system-ui,sans-serif;box-shadow:0 20px 70px #112c293b}
    #yx-batch[open]{display:flex;flex-direction:column}
    #yx-batch::backdrop{background:#112a256b}
    #yx-batch *{box-sizing:border-box}
    #yx-batch .yb-line{display:flex;align-items:center;gap:10px;flex-shrink:0;flex-wrap:wrap}
    #yx-batch .yb-pad{padding:16px 22px}
    #yx-batch .yb-end{margin-left:auto}
    #yx-batch .yb-fill{flex:1}
    #yx-batch .yb-head{border-bottom:1px solid #deddd3;background:white}
    #yx-batch .yb-title{font:700 23px/1.35 "Noto Serif CJK SC",SimSun,serif;letter-spacing:1px}
    #yx-batch .yb-hint{color:#69736f;font-size:13px;font-weight:400}
    #yx-batch label{display:flex;align-items:center;color:#435750;font-size:14px;gap:10px}
    #yx-batch :is(button,input,select,textarea){font:inherit;color:inherit;padding:7px 10px;box-shadow:none;background:white;margin:0;border:1px solid #deddd3;border-radius:5px;height:36px;width:auto;min-width:0}
    #yx-batch input[type=file]{display:none}
    #yx-batch button{cursor:pointer;white-space:nowrap;line-height:1.2}
    #yx-batch button:hover{border-color:#196552;color:#196552}
    #yx-batch button:disabled{opacity:.55;cursor:default}
    #yx-batch button.yb-yes{background:#196552;border-color:#196552;color:white;font-weight:600;min-width:138px}
    #yx-batch button.yb-yes:hover{background:#144d3e}
    #yx-batch .yb-x{border:none;background:none;line-height:1;padding:2px 6px;font-size:21px;color:#8b938d}
    #yx-batch .yb-x:hover{color:#a5432e}
    #yx-batch .yb-tools{padding:0 22px 10px}
    #yx-batch .yb-sheet{margin:0 22px;overflow:auto;flex:1;border:1px solid #deddd3;background:#fff;border-radius:6px;min-height:100px}
    #yx-batch table{background:#fff;font-size:14px;border:0;border-collapse:separate;border-spacing:0;table-layout:fixed;width:100%;min-width:854px;margin:0}
    #yx-batch :is(td,th){border:solid #e6e5dc;border-width:0 1px 1px 0;height:auto;color:#213b34;position:static;padding:0;text-align:left;background:none}
    #yx-batch th{padding:9px 10px;background:#eeeee5;position:sticky;top:0;z-index:1;font-size:13px}
    #yx-batch :is(td,th):first-child,#yx-batch :is(td,th):last-child{text-align:center;color:#76817b}
    #yx-batch td:last-child{border-right:none}
    #yx-batch td :is(input,textarea,select){border:none;background:transparent;display:block;width:100%;padding:8px 9px;border-radius:0;height:44px}
    #yx-batch td textarea{resize:vertical;min-height:44px;line-height:1.5;overflow:auto}
    #yx-batch tr:focus-within td{background:#f4f9f6}
    #yx-batch :is(input,select,textarea):focus{outline:2px solid #196552;outline-offset:-2px;background:#fff}
    #yx-batch td [aria-invalid=true]{outline:2px solid #a5432e;outline-offset:-2px;background:#fff4f1}
    #yx-batch .yb-foot{border-top:1px solid #deddd3;background:white}
    #yx-batch [role=alert]{color:#a5432e;font-size:13px;overflow:auto;max-height:55px;word-break:break-all}
    #yx-batch .yb-stat{padding:10px 22px}
    #yx-batch [data-id=batch]{width:210px}
    #yx-batch [data-id=note]{flex:1}
  `;

  window.openBatch = function openBatch({ submit, role }) {
    if (document.getElementById('yx-batch')) return;
    const defaults = {
      name: '',
      role: options.role.includes(role) ? role : '通用',
      cost: '',
      effect: '',
      side: '玩家',
      type: '待定',
    };
    const dialog = document.createElement('dialog');
    dialog.id = 'yx-batch';
    dialog.setAttribute('aria-labelledby', 'yb-title');
    dialog.innerHTML = `
      <style>${css}</style>
      <div class="yb-line yb-pad yb-head">
        <b id="yb-title" class="yb-title">批量录入</b>
        <span class="yb-hint">只需填写效果描述，其余可稍后补充。每批最多 200 张。</span>
        <button class="yb-x yb-end" data-id="close" aria-label="关闭批量录入">×</button>
      </div>
      <div class="yb-line yb-pad">
        <label>批次名称<input data-id="batch" placeholder="如 骑兵位移试验"></label>
        <label class="yb-fill">整批备注<input data-id="note" placeholder="给这批卡牌的实现说明或待讨论问题"></label>
      </div>
      <div class="yb-line yb-tools">
        <button data-id="filepick">导入 CSV</button><input data-id="file" type="file" accept=".csv,.tsv,.txt">
        <button data-id="template">下载模板</button>
        <span class="yb-hint">在表格里粘贴 Excel 多列，自动追加。无表头时按下方列序填入。</span>
        <button class="yb-end" data-id="add">＋ 加一行</button>
      </div>
      <div class="yb-sheet">
        <table aria-label="批量编辑卡牌">
          <colgroup><col style="width:44px"><col style="width:16%"><col style="width:95px"><col style="width:74px"><col><col style="width:93px"><col style="width:94px"><col style="width:45px"></colgroup>
          <thead><tr><th>行</th><th>牌名</th><th>职业</th><th>费用</th><th>效果描述 *</th><th>阵营</th><th>类型</th><th></th></tr></thead>
          <tbody></tbody>
        </table>
      </div>
      <div class="yb-line yb-stat"><span class="yb-hint" data-id="count"></span><span class="yb-hint yb-end">Tab 逐格填写，Ctrl + Enter 提交整批</span></div>
      <div class="yb-line yb-pad yb-foot"><span role="alert" class="yb-fill"></span>
        <button data-id="cancel">取消</button><button data-id="confirm" class="yb-yes">加入开发队列</button>
      </div>`;
    document.body.append(dialog);
    const el = (key) => dialog.querySelector('[data-id="' + key + '"]');
    const body = dialog.querySelector('tbody'),
      alert = dialog.querySelector('[role=alert]');
    let busy = false,
      reading = false,
      dirty = false;
    const values = (tr) =>
      Object.fromEntries(keys.map((k, i) => [k, tr.cells[i + 1].firstChild.value.trim()]));
    const filled = (r) => keys.some((k) => r[k] !== defaults[k]);
    const rows = () => [...body.rows];
    function refresh() {
      const list = rows();
      list.forEach((tr, i) => {
        tr.cells[0].textContent = i + 1;
      });
      const n = list.filter((tr) => filled(values(tr))).length;
      el('count').textContent = '已填写 ' + n + ' 张，空白行自动忽略。';
      el('add').disabled = list.length >= limit;
      return n;
    }
    function add(row = defaults) {
      const tr = body.insertRow();
      tr.insertCell();
      keys.forEach((key, index) => {
        const input = document.createElement(
          options[key] ? 'select' : key === 'effect' ? 'textarea' : 'input',
        );
        if (options[key]) options[key].forEach((v) => input.add(new Option(v, v)));
        input.value = row[key];
        input.setAttribute('aria-label', labels[index]);
        if (key === 'cost') input.inputMode = 'numeric';
        if (key === 'effect') input.placeholder = '填写效果，或粘贴表格';
        tr.insertCell().append(input);
      });
      const remove = document.createElement('button');
      remove.className = 'yb-x';
      remove.textContent = '×';
      remove.title = '删除此行';
      remove.setAttribute('aria-label', '删除此行');
      remove.onclick = () => {
        if (filled(values(tr)) && !confirm('删除这一行的内容？')) return;
        tr.remove();
        if (!body.rows.length) add();
        refresh();
      };
      tr.insertCell().append(remove);
      return tr;
    }
    function appendText(text) {
      const data = readRows(text, defaults);
      const empty = rows().filter((tr) => !filled(values(tr)));
      if (body.rows.length - empty.length + data.length > limit)
        throw Error('加上已填内容超过 200 张，请分两批录入。');
      empty.forEach((tr) => tr.remove());
      const inserted = data.map(add);
      const descriptions = inserted.map((tr) => tr.cells[4].firstChild);
      const heights = descriptions.map((el) => Math.min(130, Math.max(44, el.scrollHeight)));
      descriptions.forEach((el, i) => {
        el.style.height = heights[i] + 'px';
      });
      while (body.rows.length < 6) add();
      dirty = true;
      alert.textContent = '';
      refresh();
      inserted[0].cells[1].firstChild.focus();
    }
    function beforeUnload(e) {
      if (dirty) {
        e.preventDefault();
        e.returnValue = '';
      }
    }
    function close() {
      if (busy || (dirty && !confirm('本批卡牌还没有提交，确定放弃编辑？'))) return;
      dialog.close();
    }
    dialog.onclose = () => {
      window.removeEventListener('beforeunload', beforeUnload);
      dialog.remove();
    };
    dialog.oncancel = (e) => {
      e.preventDefault();
      close();
    };
    el('close').onclick = el('cancel').onclick = close;
    el('add').onclick = () => {
      add().cells[1].firstChild.focus();
      refresh();
    };
    el('template').onclick = () => {
      const url = URL.createObjectURL(
        new Blob(['\uFEFF' + labels.join(',') + '\r\n'], { type: 'text/csv;charset=utf-8' }),
      );
      const link = document.createElement('a');
      link.href = url;
      link.download = '弈行-卡牌批量录入模板.csv';
      link.click();
      setTimeout(() => URL.revokeObjectURL(url), 1000);
    };
    el('filepick').onclick = () => el('file').click();
    el('file').onchange = async () => {
      const f = el('file').files[0];
      if (!f || busy || reading) return;
      reading = true;
      try {
        if (f.size > 2000000) throw Error('文件超过 2 MB，请分批导入。');
        const text = new TextDecoder('utf-8', { fatal: true }).decode(await f.arrayBuffer());
        if (dialog.open) appendText(text);
      } catch (e) {
        alert.textContent =
          e instanceof TypeError ? '文件编码无法读取，请在 Excel 中另存为 CSV UTF-8。' : e.message;
      } finally {
        reading = false;
        el('file').value = '';
      }
    };
    body.onpaste = (e) => {
      const text = e.clipboardData?.getData('text/plain') || '';
      if (!text.includes('\t') && !(text.trim().includes('\n') && text.includes(','))) return;
      e.preventDefault();
      if (busy) return;
      try {
        appendText(text);
      } catch (err) {
        alert.textContent = err.message;
      }
    };
    dialog.oninput = (e) => {
      if (e.target.type === 'file') return;
      dirty = true;
      alert.textContent = '';
      e.target.removeAttribute('aria-invalid');
      refresh();
    };
    dialog.onkeydown = (e) => {
      e.stopPropagation();
      if (e.key === 'Enter' && (e.ctrlKey || e.metaKey) && !e.isComposing) {
        e.preventDefault();
        save();
      }
      if (e.key === 'Tab' && !e.shiftKey && e.target.getAttribute('aria-label') === '类型') {
        const next = e.target.closest('tr').nextElementSibling;
        if (next) {
          e.preventDefault();
          next.cells[1].firstChild.focus();
        } else if (body.rows.length < limit) {
          e.preventDefault();
          el('add').click();
        }
      }
    };
    function fail(field, msg) {
      field.setAttribute('aria-invalid', 'true');
      field.focus();
      alert.textContent = msg;
    }
    async function save() {
      if (reading || busy) return;
      const batch = el('batch').value.trim(),
        note = el('note').value.trim();
      const long = (v, n) => [...v].length > n;
      if (long(batch, 80)) return fail(el('batch'), '批次名最多 80 字。');
      if (long(note, 4000)) return fail(el('note'), '整批备注最多 4000 字。');
      const data = [];
      for (const tr of body.rows) {
        const r = values(tr);
        if (!filled(r)) continue;
        const error = (i, msg) =>
          fail(tr.cells[i].firstChild, '第 ' + (tr.sectionRowIndex + 1) + ' 行' + msg);
        if (!r.effect) return error(4, '缺少效果描述。');
        if (long(r.name, 60)) return error(1, '牌名最多 60 字。');
        if (long(r.effect, 4000)) return error(4, '效果描述最多 4000 字。');
        if (r.cost && !/^\d{1,2}$/.test(r.cost)) return error(3, '费用应为 0 至 99 的整数，或留空。');
        r.cost = r.cost === '' ? null : Number(r.cost);
        data.push(r);
      }
      if (!data.length) return fail(body.rows[0].cells[4].firstChild, '请先填入至少一张牌。');
      const enabled = [
        ...dialog.querySelectorAll('button:enabled,input:enabled,textarea:enabled,select:enabled'),
      ];
      busy = true;
      enabled.forEach((v) => (v.disabled = true));
      el('confirm').textContent = '正在保存…';
      try {
        await submit(data, batch, note);
        dirty = false;
        dialog.close();
      } catch (err) {
        alert.textContent = err.message || String(err);
      } finally {
        enabled.forEach((v) => (v.disabled = false));
        busy = false;
        el('confirm').textContent = '加入开发队列';
      }
    }
    el('confirm').onclick = save;
    for (let i = 0; i < 6; i++) add();
    refresh();
    window.addEventListener('beforeunload', beforeUnload);
    dialog.showModal();
    body.rows[0].cells[1].firstChild.focus();
  };
})();
