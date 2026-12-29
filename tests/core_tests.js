// 브라우저(헤드리스 Chrome)에서 실행되는 코어 테스트. window.__SAMPLE 은 게임의 charts/sample/nm.json.
(function () {
  const results = [];
  const eq = (a, b) => JSON.stringify(a) === JSON.stringify(b);
  const t = (name, fn) => {
    try { const r = fn(); results.push({ name, ok: r === true || r === undefined, detail: r === true || r === undefined ? '' : String(r) }); }
    catch (e) { results.push({ name, ok: false, detail: 'throw ' + e.message }); }
  };
  const C = Core;
  const sample = window.__SAMPLE;

  t('샘플 왕복(load→save)이 원본과 동일', () => {
    const out = C.toJSON(C.fromJSON(sample));
    // 원본은 배열 순서가 곡 진행순이 아닐 수 있으므로 시간 정렬 후 비교
    const key = (n) => C.noteStart(n) + '|' + n.type + '|' + JSON.stringify(n);
    const norm = (o) => JSON.stringify({ ...o, notes: o.notes.map((n) => JSON.stringify(n)).sort() });
    const o2 = JSON.parse(JSON.stringify(sample));
    return norm(out) === norm(o2) || 'mismatch';
  });
  t('샘플 통계: tap60 hold6 flick8 field3', () => {
    const s = C.stats(C.fromJSON(sample));
    return (s.tap === 60 && s.hold === 6 && s.flick === 8 && s.field === 3) || JSON.stringify(s);
  });
  t('샘플 검증: 오류 없음', () => {
    const errs = C.validate(C.fromJSON(sample)).filter((i) => i.level === 'error');
    return errs.length === 0 || JSON.stringify(errs);
  });
  t('hold 1500ms @120BPM tick = 24 (1/8박=62.5ms, 마지막=end)', () => {
    const tm = new C.Timing([{ time: 0, bpm: 120 }]);
    const ticks = tm.tickTimes(10500, 12000, 0.125);
    return (ticks.length === 24 && ticks[0] === 10562.5 && ticks[23] === 12000) || JSON.stringify(ticks.slice(-2));
  });
  t('짧은 구간도 끝 tick 은 항상 존재', () => {
    const tm = new C.Timing([{ time: 0, bpm: 120 }]);
    return eq(tm.tickTimes(0, 10, 0.125), [10]);
  });
  t('BPM 구간 안 변화: tick 간격이 그 시점 BPM 으로 바뀜', () => {
    const tm = new C.Timing([{ time: 0, bpm: 120 }, { time: 1000, bpm: 60 }]);
    const ticks = tm.tickTimes(875, 1300, 0.125); // 875 +62.5=937.5, +62.5=1000 (BPM 60 시작) → +125
    return eq(ticks, [937.5, 1000, 1125, 1250, 1300]) || JSON.stringify(ticks);
  });
  t('timing 정렬/기본값', () => eq(new C.Timing([]).pts, [{ time: 0, bpm: 120 }]));
  t('snap 1/4 @120BPM', () => new C.Timing([{ time: 0, bpm: 120 }]).snap(740, 4) === 500 + 0 || new C.Timing([{ time: 0, bpm: 120 }]).snap(740, 4));
  t('snap 은 BPM 변화 지점에서 그리드 재시작', () => {
    const tm = new C.Timing([{ time: 0, bpm: 120 }, { time: 1100, bpm: 120 }]);
    return tm.snap(1360, 4) === 1600 || tm.snap(1360, 4);
  });
  t('fieldAt 선형 보간', () => {
    const f = { keys: [{ time: 0, center: 0.2, width: 0.2 }, { time: 1000, center: 0.6, width: 0.4 }] };
    const a = C.fieldAt(f, 500);
    return (Math.abs(a.center - 0.4) < 1e-9 && Math.abs(a.width - 0.3) < 1e-9) || JSON.stringify(a);
  });

  const mk = (notes, timing) => ({ meta: { title: 't', audio: 'a.wav', offset: 0, level: 1, difficulty: 'N' }, timing: timing || [{ time: 0, bpm: 120 }], notes: notes.map((n, i) => ({ id: i + 1, ...n })), extra: {} });
  const lv = (chart, level) => C.validate(chart).filter((i) => i.level === level).map((i) => i.msg);

  t('오류: lane 범위/hold end/flick x,dir/field keys', () => {
    const e = lv(mk([
      { type: 'tap', time: 0, lane: 4 },
      { type: 'hold', time: 100, end: 100, lane: 0 },
      { type: 'flick', time: 0, x: 1.2, dir: 'up' },
      { type: 'field', keys: [{ time: 0, center: 0.5, width: 0.3 }] },
    ]), 'error');
    return e.length >= 5 || e.join(' / ');
  });
  t('플릭 width: 범위 밖은 오류, 없으면 기본값, 저장 시 유지', () => {
    const bad = lv(mk([{ type: 'flick', time: 0, x: 0.5, dir: 'left', width: 0.01 }, { type: 'flick', time: 1000, x: 0.5, dir: 'left', width: 1.5 }]), 'error');
    const good = lv(mk([{ type: 'flick', time: 0, x: 0.5, dir: 'left', width: 0.3 }, { type: 'flick', time: 1000, x: 0.5, dir: 'left' }]), 'error');
    const out = C.toJSON(mk([{ type: 'flick', time: 0, x: 0.5, dir: 'left', width: 0.3 }, { type: 'flick', time: 1000, x: 0.5, dir: 'left' }])).notes;
    return (bad.length === 2 && good.length === 0 && out[0].width === 0.3 && !('width' in out[1]) && C.flickWidth(out[1]) === C.K.FLICK_DEFAULT_WIDTH)
      || JSON.stringify([bad, good, out]);
  });
  t('경고: 필드 길이 순간이동하면 알리고, 따라갈 수 있는 길과 폭만 바뀌는 필드는 조용', () => {
    const w = (keys) => lv(mk([{ type: 'field', keys: keys.map(([time, center, width]) => ({ time, center, width })) }]), 'warn').filter((m) => m.includes('너무 빨리'));
    const jump = w([[1000, 0.2, 0.3], [2000, 0.2, 0.3], [2001, 0.8, 0.3], [3000, 0.8, 0.3]]);
    const twice = w([[1000, 0.2, 0.3], [2000, 0.2, 0.3], [2001, 0.8, 0.3], [4000, 0.8, 0.3], [4001, 0.2, 0.3], [5000, 0.2, 0.3]]);
    const small = w([[1000, 0.4, 0.3], [2000, 0.4, 0.3], [2001, 0.5, 0.3], [3000, 0.5, 0.3]]);
    const slow = w([[1000, 0.2, 0.3], [2000, 0.8, 0.3], [3000, 0.2, 0.3]]);
    const width = w([[1000, 0.5, 0.3], [1050, 0.5, 1], [1100, 0.5, 0.1], [1150, 0.5, 0.7], [2000, 0.5, 0.1]]);
    return (jump.length === 1 && jump[0].includes('2.0') && jump[0].includes('0.20 → 0.80') && twice.length === 2 && !small.length && !slow.length && !width.length) || JSON.stringify([jump, twice, small, slow, width]);
  });
  t('오류: 필드 시간 겹침', () => {
    const e = lv(mk([
      { type: 'field', keys: [{ time: 0, center: 0.5, width: 0.3 }, { time: 1000, center: 0.5, width: 0.3 }] },
      { type: 'field', keys: [{ time: 1000, center: 0.5, width: 0.3 }, { time: 2000, center: 0.5, width: 0.3 }] },
    ]), 'error');
    return e.length === 1 || e.join(' / ');
  });
  t('오류: 필드 키 시간이 오름차순이 아님', () => {
    const e = lv(mk([{ type: 'field', keys: [{ time: 1000, center: 0.5, width: 0.3 }, { time: 500, center: 0.5, width: 0.3 }] }]), 'error');
    return e.length >= 1;
  });
  t('오류: 같은 레인 tap-hold 겹침, 다른 레인은 OK', () => {
    const w = lv(mk([{ type: 'hold', time: 0, end: 1000, lane: 0 }, { type: 'tap', time: 500, lane: 0 }, { type: 'tap', time: 500, lane: 1 }]), 'error');
    return w.filter((m) => m.includes('겹칩니다')).length === 1 || w.join(' / ');
  });
  t('오류: 같은 레인 같은 시각 탭 2개 (게임에서 MISS 가 같이 뜸)', () => {
    const e = lv(mk([{ type: 'tap', time: 500, lane: 0 }, { type: 'tap', time: 500, lane: 0 }]), 'error');
    return e.filter((m) => m.includes('겹칩니다')).length === 1 || e.join(' / ');
  });
  t('오류: 같은 레인 몇 ms 차이 탭 (스냅 밖 노트 복붙 후 격자에 찍음), 20ms 이상은 OK', () => {
    const e = lv(mk([{ type: 'tap', time: 47493, lane: 1 }, { type: 'tap', time: 47500, lane: 1 }, { type: 'tap', time: 48000, lane: 1 }, { type: 'tap', time: 48020, lane: 1 }]), 'error');
    return (e.length === 1 && e[0].includes('7ms')) || e.join(' / ');
  });
  t('dedupeLanes: 몇 ms 차이도 하나로, 먼저 있던 노트를 남김', () => {
    const c = mk([{ type: 'tap', time: 47493, lane: 1 }, { type: 'tap', time: 47500, lane: 1 }, { type: 'tap', time: 47530, lane: 1 }]);
    const k = C.dedupeLanes(c);
    return (k === 1 && c.notes.map((n) => n.time).join() === '47493,47530') || JSON.stringify([k, c.notes]);
  });
  t('dedupeLanes: 같은 레인·시각 중복만 지우고 홀드/긴 홀드를 남김', () => {
    const c = mk([
      { type: 'tap', time: 500, lane: 0 }, { type: 'tap', time: 500, lane: 0 }, { type: 'tap', time: 500, lane: 1 },
      { type: 'tap', time: 1000, lane: 2 }, { type: 'hold', time: 1000, end: 1500, lane: 2 }, { type: 'hold', time: 1000, end: 2000, lane: 2 },
      { type: 'flick', time: 500, x: 0.5, dir: 'left' },
    ]);
    const k = C.dedupeLanes(c);
    const l2 = c.notes.filter((n) => n.lane === 2);
    return (k === 3 && c.notes.length === 4 && l2.length === 1 && l2[0].end === 2000 && lv(c, 'error').length === 0) || JSON.stringify([k, c.notes]);
  });
  t('경고: flick 촘촘/방향급변', () => {
    const w = lv(mk([{ type: 'flick', time: 0, x: 0.5, dir: 'left' }, { type: 'flick', time: 200, x: 0.5, dir: 'right' }, { type: 'flick', time: 500, x: 0.5, dir: 'left' }]), 'warn');
    return w.some((m) => m.includes('간격')) && w.some((m) => m.includes('급변')) || w.join(' / ');
  });
  t('경고: 필드 첫 center 도달 불가', () => {
    const w = lv(mk([{ type: 'field', keys: [{ time: 100, center: 0.95, width: 0.2 }, { time: 600, center: 0.9, width: 0.2 }] }]), 'warn');
    return w.some((m) => m.includes('도달')) || w.join(' / ');
  });
  t('toJSON: 정수 ms 반올림, 키 정렬, id 제거, extra 보존', () => {
    const c = mk([{ type: 'tap', time: 150.6, lane: 1 }, { type: 'field', keys: [{ time: 900.4, center: 0.5004, width: 0.3 }, { time: 100.5, center: 0.2, width: 0.3 }] }]);
    c.extra = { editor: { grid: 16 } };
    const o = C.toJSON(c);
    const f = o.notes.find((n) => n.type === 'field');
    return (o.notes[0].type === 'field' && f.keys[0].time === 101 && f.keys[1].time === 900 && f.keys[1].center === 0.5 &&
      o.notes[1].time === 151 && !('id' in o.notes[1]) && o.editor.grid === 16) || JSON.stringify(o);
  });
  t('stats: 판정 수 = tap1 + flick1 + hold(1+tick) + field tick', () => {
    const s = C.stats(mk([
      { type: 'tap', time: 0, lane: 0 }, { type: 'flick', time: 0, x: 0.5, dir: 'left' },
      { type: 'hold', time: 0, end: 1500, lane: 1 },
      { type: 'field', keys: [{ time: 0, center: 0.5, width: 0.3 }, { time: 1000, center: 0.5, width: 0.3 }] },
    ]));
    // hold 24 tick, field 1000ms/62.5 = 16 tick → 1+1+(1+24)+16 = 43
    return s.judgments === 43 || JSON.stringify(s);
  });

  /* ---------------- 플레이 테스트 판정 (judge.gd 와 같은 규칙) ---------------- */
  const PJ = window.PlayTest.PlayJudge, G = window.PlayTest.GRADE;
  const tm120 = new C.Timing([{ time: 0, bpm: 120 }]);
  const judgeOf = (notes, from, opts) => {
    const log = [];
    const j = new PJ(mk(notes), tm120, from == null ? -1e9 : from, Object.assign({ onJudge: (r, g, d, tick) => log.push([r.type, g, tick]) }, opts));
    return [j, log];
  };
  t('[play] 탭: ±35 PERFECT, ±70 GREAT, 너무 이르면 무시, 지나면 MISS', () => {
    const [j, log] = judgeOf([{ type: 'tap', time: 1000, lane: 0 }, { type: 'tap', time: 2000, lane: 0 }, { type: 'tap', time: 3000, lane: 1 }]);
    j.press(0, 1030); j.release(0, 1040);
    j.press(0, 1900); // 이름 → 무시
    j.press(0, 1950); j.release(0, 1960);
    j.advance(3071);
    return eq(log, [['tap', G.PERFECT, false], ['tap', G.GREAT, false], ['tap', G.MISS, false]]) && j.fast === 1 && j.maxCombo === 2 || JSON.stringify([log, j.fast]);
  });
  t('[play] 홀드: 누르고 있으면 tick PERFECT, 놓고 150ms 지나면 MISS, 총 판정 수 = stats', () => {
    const notes = [{ type: 'hold', time: 0, end: 500, lane: 2 }];
    const [j, log] = judgeOf(notes);
    j.press(2, 0); j.release(2, 250); j.advance(600);
    const ticks = log.filter((e) => e[2]);
    const p = ticks.filter((e) => e[1] === G.PERFECT).length, m = ticks.filter((e) => e[1] === G.MISS).length;
    // 250 에 뗌: 62.5~250 PERFECT 4, 312.5/375 유예 안 PERFECT 2, 437.5/500 MISS 2
    return (j.total === C.stats(mk(notes)).judgments && p === 6 && m === 2) || JSON.stringify([j.total, p, m]);
  });
  t('[play] 홀드: GREAT 안에서 늦게 누르면 그 전에 지나간 tick 도 이어지고, 놓치면 MISS', () => {
    const notes = [{ type: 'hold', time: 1000, end: 1500, lane: 0 }];   // 첫 tick = 1062.5
    const [a, la] = judgeOf(notes);
    a.advance(1065); const waits = la.length === 0;
    a.press(0, 1068); const late = eq(la, [['hold', G.GREAT, false], ['hold', G.PERFECT, true]]);
    a.advance(1501); const all = la.length === a.total && a.combo === a.total && a.counts[2] === 0;
    const [b, lb] = judgeOf(notes);
    b.advance(1070); const still = lb.length === 0;
    b.advance(1071); const miss = eq(lb, [['hold', G.MISS, false], ['hold', G.MISS, true]]);
    b.press(0, 1100); b.advance(1501); const rest = lb.length === b.total && b.counts[2] === 2 && b.counts[0] === 7;
    const [c, lc] = judgeOf(notes);
    c.press(0, 900); c.advance(1063); const held = eq(lc, [['hold', G.PERFECT, true]]); // 일찍 눌러 계속 누르고 있으면 기다리지 않는다
    return (waits && late && all && still && miss && rest && held) || JSON.stringify([waits, late, all, still, miss, rest, held]);
  });
  t('[play] 테스트 중 편집: 머리를 기다리던 홀드 tick 도 이어진다', () => {
    const chart = mk([{ type: 'hold', time: 1000, end: 1500, lane: 0 }, { type: 'tap', time: 3000, lane: 1 }]);
    const log = [];
    let j = new PJ(chart, tm120, 0, { onJudge: (r, g, d, tick) => log.push([g, tick]) });
    j.advance(1065);
    chart.notes[1].time = 3500;                                   // 기다리는 동안 다른 노트를 고침
    j = j.rebuild(chart, tm120);
    j.press(0, 1068); j.advance(1501); j.press(1, 3500);
    return (eq(log.slice(0, 2), [[G.GREAT, false], [G.PERFECT, true]]) && log.length === j.total && j.combo === j.total) || JSON.stringify([log, j.combo, j.total]);
  });
  t('[play] 필드: 이탈 150ms 이내 tick 은 판정 없음, 넘으면 MISS', () => {
    const notes = [{ type: 'field', keys: [{ time: 0, center: 0.5, width: 0.2 }, { time: 1000, center: 0.5, width: 0.2 }] }];
    const [j, log] = judgeOf(notes, null, { graceMs: 150 });
    j.setCursor(0.5, 0); j.advance(250);           // 0~250: 안 → 4 tick PERFECT
    j.setCursor(0.9, 250); j.advance(1000);        // 250 이탈: 312.5/375 skip, 437.5부터 MISS
    const g = log.map((e) => e[1]);
    const perf = g.filter((x) => x === G.PERFECT).length, miss = g.filter((x) => x === G.MISS).length;
    return (perf === 4 && miss === 10 && j.total === 16) || JSON.stringify([perf, miss, j.total]);
  });
  t('[play] 플릭: 방향+속도로 통과해야 인정, 윈도우 밖 MISS', () => {
    const [j, log] = judgeOf([{ type: 'flick', time: 1000, x: 0.5, dir: 'right' }, { type: 'flick', time: 2000, x: 0.5, dir: 'left' }]);
    j.setCursor(0.3, 990); j.setCursor(0.7, 1000);  // 오른쪽으로 빠르게 통과 → PERFECT
    j.setCursor(0.3, 1500);                          // 왼쪽 통과지만 너무 이름 (500ms 전) → 무시
    j.advance(2131);
    return eq(log, [['flick', G.PERFECT, false], ['flick', G.MISS, false]]) || JSON.stringify(log);
  });
  t('[play] 플릭 폭: 폭 안에서 움직이면 인정, 폭 밖이면 MISS', () => {
    const [j, log] = judgeOf([{ type: 'flick', time: 1000, x: 0.5, dir: 'right', width: 0.6 }, { type: 'flick', time: 2000, x: 0.5, dir: 'right', width: 0.1 }]);
    j.setCursor(0.25, 990); j.setCursor(0.4, 1000);  // 중심(0.5)은 안 넘었지만 폭 0.6 안 → PERFECT
    j.setCursor(0.05, 1500);
    j.setCursor(0.05, 1990); j.setCursor(0.3, 2000); // 폭 0.1 (0.45~0.55) 에 못 미침 → MISS
    j.advance(2131);
    return eq(log, [['flick', G.PERFECT, false], ['flick', G.MISS, false]]) || JSON.stringify(log);
  });
  t('[play] 플릭: 커서가 화면 끝에 있어도 그쪽으로 더 튕기면 인정, 폭 밖이면 그대로 MISS', () => {
    const [j, log] = judgeOf([{ type: 'flick', time: 1000, x: 0.75, dir: 'right' }, { type: 'flick', time: 2000, x: 0.5, dir: 'right' }]);
    j.setCursor(1, 500);
    for (let i = 0; i < 3; i++) j.moveCursor(40, 1000 + i * 7, 1);   // 끝에서 더 튕김 → PERFECT
    for (let i = 0; i < 3; i++) j.moveCursor(40, 2000 + i * 7, 1);   // 커서(1.0)가 폭(0.185~0.815) 밖 → 인정 안 함
    j.moveCursor(-30, 2020, 1);                                      // 바로 돌아오면 민 거리는 속도에 안 남는다
    const back = j._velocity() < 0;
    j.advance(2131);
    return (back && j.cursor === 0.97 && eq(log, [['flick', G.PERFECT, false], ['flick', G.MISS, false]])) || JSON.stringify([log, back, j.cursor]);
  });
  t('[play] 시작 지점 이전 노트는 판정하지 않음', () => {
    const [j] = judgeOf([{ type: 'tap', time: 500, lane: 0 }, { type: 'tap', time: 1500, lane: 0 }], 1000);
    return j.total === 1 || j.total;
  });
  t('[play] 테스트 중 편집: 점수/콤보 유지, 지나간 새 노트는 무시, 옮긴 노트는 새 위치로 판정', () => {
    const chart = mk([{ type: 'tap', time: 1000, lane: 0 }, { type: 'tap', time: 2000, lane: 1 }]);
    const log = [];
    let j = new PJ(chart, tm120, 0, { onJudge: (r, g) => log.push(g) });
    j.press(0, 1000); j.release(0, 1010); j.advance(1200);
    chart.notes[1].time = 2500;                                   // 아직 안 온 노트 옮기기
    chart.notes.push({ id: 99, type: 'tap', time: 600, lane: 2 }); // 이미 지나간 시각에 추가
    j = j.rebuild(chart, tm120);
    j.press(1, 2000); j.release(1, 2010);                         // 옛 위치 → 너무 이름, 무시
    j.press(1, 2500); j.advance(2600);
    return (eq(log, [G.PERFECT, G.PERFECT]) && j.combo === 2 && j.total === 2 && j.score === 1000000) || JSON.stringify([log, j.combo, j.total, j.counts]);
  });
  t('[play] 오토: 샘플 전체 ALL PERFECT, 판정 수 = stats', () => {
    const chart = C.fromJSON(sample);
    const j = new PJ(chart, new C.Timing(chart.timing), -1e9, { auto: true });
    for (let now = 0; now <= j.lastEnd + 200; now += 16) j.advance(now);
    return (j.counts[0] === j.total && j.total === C.stats(chart).judgments && j.score === 1000000) || JSON.stringify([j.counts, j.total, C.stats(chart).judgments]);
  });

  /* ---------------- 자동 생성 (합성 신호: 128 BPM, 첫 박 370ms, 킥 = 박 / 하이햇 = 엇박) ---------------- */
  const AC = window.AutoChart;
  const synth = (() => {
    const sr = 22050, dur = 24, bpm = 128, first = 0.37, x = new Float32Array(sr * dur);
    let seed = 7; const rnd = () => ((seed = (seed * 16807) % 2147483647) / 2147483647) * 2 - 1;
    for (let k = 0; ; k++) {
      const t = first + (k * 60) / bpm / 2; if (t > dur - 1) break;
      const i0 = Math.floor(t * sr), kick = k % 2 === 0;
      for (let i = 0; i < sr * 0.15; i++) {
        const tt = i / sr;
        x[i0 + i] += kick ? (k % 8 === 0 ? 0.9 : 0.6) * Math.sin(2 * Math.PI * 60 * tt) * Math.exp(-tt * 25) : 0.25 * rnd() * Math.exp(-tt * 60);
      }
    }
    return AC.analyze([x], sr);
  })();
  const tempo = AC.estimateTempo(synth);
  t('[auto] BPM / 첫 박 추정 (킥 기준, 하이햇 엇박에 안 끌려감)', () => {
    const beat = 60000 / 128, err = Math.abs(((tempo.firstBeatMs - 370) % beat + beat * 1.5) % beat - beat / 2);
    return (tempo.bpm === 128 && err <= 20) || JSON.stringify(tempo);
  });
  t('[auto] 난이도별 생성: EZ < NM < HD, 검사 오류 없음, 노트는 소리 위', () => {
    const off = -Math.round(tempo.firstBeatMs), tm = new C.Timing([{ time: 0, bpm: tempo.bpm }]);
    const counts = [], step = 60000 / 128 / 2;
    for (const diff of ['EZ', 'NM', 'HD']) {
      const r = AC.generate(synth, tm, off, { diff, air: true, seed: 5 });
      const errs = C.validate(mk(r.notes.map((n, i) => ({ ...n, id: i + 1 })))).filter((i) => i.level === 'error');
      if (errs.length) return diff + ' ' + JSON.stringify(errs);
      const offGrid = r.notes.filter((n) => n.type === 'tap').filter((n) => { const m = (((n.time - off - 370) % step) + step) % step; return Math.min(m, step - m) > 25; });
      if (offGrid.length) return diff + ' 소리 없는 곳 노트 ' + offGrid.length;
      if (!r.notes.some((n) => n.type === 'field')) return diff + ' field 없음';
      counts.push(r.notes.filter((n) => n.type !== 'field').length);
    }
    return (counts[0] < counts[1] && counts[1] < counts[2]) || JSON.stringify(counts);
  });
  t('[auto] 변속곡: BPM 이 마디 중간에 바뀌어도 노트가 겹치지 않는다', () => {
    const off = -Math.round(tempo.firstBeatMs), tm = new C.Timing([{ time: 0, bpm: 128 }, { time: 3751, bpm: 97 }, { time: 6226, bpm: 64 }, { time: 9040, bpm: 210 }, { time: 12184, bpm: 128 }]);
    for (const diff of ['EZ', 'NM', 'HD']) for (let seed = 1; seed <= 40; seed++) {
      const c = mk(AC.generate(synth, tm, off, { diff, air: true, seed, density: seed % 2 ? 1 : 1.5 }).notes.map((n, i) => ({ ...n, id: i + 1 })));
      const errs = C.validate(c).filter((i) => i.level === 'error');
      if (errs.length) return `${diff} ${seed} ${errs[0].msg}`;
      const ts = c.notes.filter((n) => n.type !== 'field').map((n) => n.time).sort((a, b) => a - b), near = ts.findIndex((v, i) => i && v !== ts[i - 1] && v - ts[i - 1] < 20);
      if (near > 0) return `${diff} ${seed} ${ts[near - 1]}ms 와 ${ts[near]}ms`; // 바뀌는 자리에 거의 같은 시각의 노트 두 개
    }
    return true;
  });

  /* ---------------- .osu 불러오기 ---------------- */
  // 150 BPM(한 박 400ms), 첫 박 1000ms. 레인 x = 64/192/320/448. 마지막 두 줄은 같은 레인 겹침
  const osuText = (mode, keys) => ['osu file format v14', '', '[General]', 'AudioFilename: a.mp3', 'Mode: ' + mode, '', '[Metadata]', 'Title:T', 'TitleUnicode:제목', 'Version:x', '',
    '[Difficulty]', 'CircleSize:' + keys, '', '[TimingPoints]', '1000,400,4,2,1,60,1,0', '1000,-100,4,2,1,60,0,0', '5000,400,4,2,1,60,1,0', '',
    '[HitObjects]', '64,192,1000,1,0,0:0:0:0:', '192,192,1100,1,0,0:0:0:0:', '320,192,1133,1,0,0:0:0:0:', '448,192,1400,128,0,2200:0:0:0:0:', '448,192,2200,1,0,0:0:0:0:', '64,192,1005,1,0,0:0:0:0:'].join('\r\n');
  const bad = (f) => { try { f(); return false; } catch (e) { return e.message; } };
  const osuP = C.parseOsu(osuText(3, 4));
  t('[osu] 읽기: 레인 / 홀드 끝 / BPM (스크롤 속도 줄과 같은 BPM 반복은 무시)', () =>
    (osuP.points.length === 1 && osuP.points[0].bpm === 150 && osuP.title === '제목' && osuP.notes.length === 6
      && osuP.notes.some((n) => n.type === 'hold' && n.lane === 3 && n.time === 1400 && n.end === 2200)) || JSON.stringify(osuP));
  t('[osu] 다른 모드 / 다른 키 수 / 엉뚱한 파일은 거부', () => !!(bad(() => C.parseOsu(osuText(0, 4))) && bad(() => C.parseOsu(osuText(3, 7))) && bad(() => C.parseOsu('hello'))));
  t('[osu] 박자도 가져오기: 첫 박 = 마디 첫 박, 소리 보정은 offset 으로, 겹친 노트 제거, 저장 가능', () => {
    const c = C.defaultChart(), r = C.convertOsu(osuP, c, { useTiming: true, shift: 24 });
    c.timing = r.timing; c.meta.offset = r.offset; c.notes = r.notes.map((n, i) => ({ ...n, id: i + 1 }));
    const errs = C.validate(c).filter((i) => i.level === 'error');
    const at = (l) => r.notes.filter((n) => n.lane === l).map((n) => n.time);
    // 곡 시간 0 = 오디오 1000ms (+24). 1133 = 셋잇단(133.33) → 133
    return (r.offset === -1024 && r.timing[0].bpm === 150 && at(0).join() === '0' && at(1).join() === '100' && at(2).join() === '133' && at(3).join() === '400,1200'
      && r.notes.find((n) => n.type === 'hold').end === 1140 && r.dropped === 1 && !errs.length) || JSON.stringify([r, errs]);
  });
  t('[osu] 박자선 유지: 가까운 박에 맞추고 BPM/offset 은 그대로', () => {
    const c = C.defaultChart(); c.timing = [{ time: 0, bpm: 150 }]; c.meta.offset = -230; // 박 = 오디오 230, 630, 1030 …
    const r = C.convertOsu(osuP, c, { useTiming: false, shift: 24 });
    return (r.sameBpm && Math.abs(r.move - 30) < 1e-6 && r.offset === -230 && r.notes[0].time === 800) || JSON.stringify(r);
  });
  t('[osu] 소리에 맞추기: 타격음이 17ms 늦으면 +17, 소리가 없으면 0', () => {
    const sr = 44100, x = new Float32Array(sr * 10), times = [];
    let seed = 3; const rnd = () => ((seed = (seed * 16807) % 2147483647) / 2147483647) * 2 - 1;
    for (let k = 1; k < 24; k++) { times.push(k * 400); const o = Math.round(((k * 400 + 17) / 1000) * sr); for (let i = 0; i < 2000; i++) x[o + i] = 0.5 * rnd() * Math.exp(-i / 500); }
    const a = AC.attackShift([x], sr, times, 48), z = AC.attackShift([new Float32Array(sr * 10)], sr, times, 48);
    return (Math.abs(a.shift - 17) <= 1 && a.confidence > 1.8 && z.shift === 0) || JSON.stringify([a, z]);
  });

  t('[재생] 디코딩한 소리를 WAV 로: 머리말과 좌우 표본이 맞고 넘치는 값은 자른다', () => {
    const b = C.wavBytes([new Float32Array([0, 0.5, 2]), new Float32Array([-0.5, -2, 0])], 48000), v = new DataView(b), s = [...new Int16Array(b, 44)];
    return (b.byteLength === 56 && v.getUint32(24, true) === 48000 && v.getUint16(22, true) === 2 && v.getUint32(40, true) === 12 && s.join() === '0,-16383,16383,-32767,32767,0') || JSON.stringify(s);
  });

  t('[지직] 저장/읽기: 세기는 남고 0 은 지운다', () => {
    const mk = (noise) => ({ id: 1, type: 'field', noise, keys: [{ time: 0, center: 0.5, width: 0.3 }, { time: 1000, center: 0.5, width: 0.3 }] });
    const c = C.defaultChart(); c.notes = [mk(0.7), { ...mk(0), id: 2, keys: mk(0).keys.map((k) => ({ ...k, time: k.time + 2000 })) }];
    const o = C.toJSON(c);
    return (o.notes[0].noise === 0.7 && !('noise' in o.notes[1]) && C.fromJSON(o).notes[0].noise === 0.7) || JSON.stringify(o.notes);
  });
  t('[지직] 조각: 시간 안에 있고, 같은 시각이면 같고, 박이 지나면 바뀐다. 키프레임에서 꺾인다', () => {
    const n = { type: 'field', noise: 0.7, keys: [{ time: 0, center: 0.5, width: 0.3 }, { time: 500, center: 0.6, width: 0.3 }, { time: 1000, center: 0.5, width: 0.3 }] };
    const at = (t) => C.fieldTears(n, 100, 900, C.glitchPulse(new C.Timing([{ time: 0, bpm: 120 }]), t)), a = at(100), s = JSON.stringify;
    const torn = a.filter((p) => p[6] !== 0).length;
    return (a.every((p) => p[0] >= 100 && p[1] <= 900 && p[1] > p[0] && p[3] > p[2] && p[5] > p[4] && !(p[0] < 500 && p[1] > 500)) && torn > 2 && torn < a.length && s(a) === s(at(100)) && s(a) !== s(at(400))) || `${torn}/${a.length}`;
  });
  t('[지직] 모양 1 / 2: 1 일 때만 파일에 적고, 모양 1 은 시간 안에서 잘게 나뉜다', () => {
    const mk = (extra, t0) => ({ type: 'field', keys: [{ time: t0, center: 0.5, width: 0.3 }, { time: t0 + 1000, center: 0.5, width: 0.3 }], ...extra });
    const c = C.defaultChart(); c.notes = [mk({ noise: 0.7, noise_style: 1 }, 0), mk({ noise: 0.7, noise_style: 2 }, 2000), mk({ noise_style: 1 }, 4000)];
    const o = C.fromJSON(C.toJSON(c)).notes, a = C.fieldTears1(o[0], 100, 900, 300);
    return (o[0].noise_style === 1 && !('noise_style' in o[1]) && !('noise_style' in o[2]) && C.noiseStyle(o[0]) === 1 && C.noiseStyle(o[1]) === 2
      && a.length > 15 && a.every((p) => p[0] >= 100 && p[1] <= 900 && p[1] > p[0] && p[3] > p[2])) || JSON.stringify([o, a.length]);
  });
  t('[연출] 곡 시간으로 계산한 값: 글리치 1 과 2 는 따로, 발광은 사그라들고, 회전은 끝나면 0', () => {
    const fx = [{ type: 'glitch1', time: 0, duration: 500, strength: 0.4 }, { type: 'glitch', time: 100, duration: 500, strength: 0.8 }, { type: 'flash', time: 1000, duration: 0, side: 'right' }, { type: 'spin', time: 2000, duration: 1000, turns: 1, dir: 'ccw' }, { type: 'zoom', time: 0 }];
    const s = (t) => C.fxSample(fx, t), near = (a, b) => Math.abs(a - b) < 1e-9;
    return (s(50).glitch1 === 0.4 && s(50).glitch === 0 && s(150).glitch === 0.8 && s(150).glitchT === 50 && s(700).glitch1 === 0 && s(700).glitch === 0 && s(1000).flashR === 1 && s(1000).flashL === 0
      && near(s(1225).flashR, 0.25) && near(s(2500).spin, Math.PI) && s(3000).spin === 0) || JSON.stringify([50, 150, 700, 1000, 1225, 2500, 3000].map(s));
  });
  t('[지직] 글리치 박자: 정박이 가장 세고, 찢어진 뒤 잦아들고, BPM 이 바뀌면 거기서 새로 센다', () => {
    const tm = new C.Timing([{ time: 0, bpm: 120 }, { time: 4000, bpm: 200 }]), p = (t) => C.glitchPulse(tm, t);
    return (p(500).power === 1 && p(550).power === 0.6 && p(600).power === 0.32 && p(750).power === 0.85 && p(500).tick === 4 && p(4000).tick === 0 && p(4000).power === 1) || JSON.stringify([500, 550, 600, 750, 4000].map(p));
  });

  t('[부담] 왼손 = 초당 바닥 노트, 오른손 = 플릭과 필드 이동 (필드 안에 머물 수 있으면 0)', () => {
    const c = C.defaultChart(), field = (a, b, w) => ({ type: 'field', keys: [{ time: 5000, center: a, width: w }, { time: 6000, center: b, width: w }] });
    c.notes = [0, 200, 400, 600, 800].map((d, i) => ({ type: 'tap', time: 1000 + d, lane: i % 4 }));
    const tap = C.handLoad(c, 8000);
    c.notes = [field(0.2, 0.7, 0.2)]; const move = C.handLoad(c, 8000);
    c.notes = [field(0.45, 0.55, 0.4)]; const still = C.handLoad(c, 8000);
    c.notes = [{ type: 'flick', time: 3000, x: 0.5, dir: 'left' }, { type: 'flick', time: 3300, x: 0.5, dir: 'right' }]; const flick = C.handLoad(c, 8000);
    const at = (a, ms) => a[ms / tap.step];
    return (tap.maxLeft === 5 && at(tap.left, 1500) === 5 && at(tap.left, 3000) === 0 && tap.maxRight === 0 && move.maxRight > 1 && move.maxRight <= 2 && move.maxLeft === 0
      && still.maxRight === 0 && flick.maxRight === 2) || JSON.stringify([tap.maxLeft, move.maxRight, still.maxRight, flick.maxRight]);
  });
  t('[부담] 양손 겹침: 둘 다 바쁠 때만, 난이도마다 기준이 다르다', () => {
    const c = C.defaultChart(), taps = (t0) => [0, 250, 500, 750].map((d, i) => ({ type: 'tap', time: t0 + d, lane: i }));
    c.notes = [...taps(2000), ...taps(6000), { type: 'flick', time: 6400, x: 0.5, dir: 'left' }, { type: 'flick', time: 9000, x: 0.5, dir: 'left' },
      ...taps(10000), { type: 'flick', time: 11100, x: 0.5, dir: 'left' }]; // 바닥이 끝난 뒤의 플릭은 겹친 것이 아니다
    const w = C.handLoad(c, 14000), hd = C.busySpans(w, 'HD'), nm = C.busySpans(w, 'NM');
    return (hd.length === 1 && hd[0].start >= 5500 && hd[0].end <= 7500 && nm.length === 1 && nm[0].end - nm[0].start >= hd[0].end - hd[0].start && C.busySpans(C.handLoad(C.defaultChart(), 5000), 'NM').length === 0) || JSON.stringify([hd, nm]);
  });
  t('[망가진 파일] 읽을 수 없는 노트는 빼고, 터무니없는 BPM/시각은 오류로 알린다', () => {
    const c = C.fromJSON({ meta: null, timing: null, notes: [null, 3, { type: 'tap' }, { type: 'field' }, { type: 'field', keys: [] }, { type: 'tap', time: 1e9, lane: 0 }, { type: 'tap', time: 500, lane: 1 }] });
    const d = C.defaultChart(); d.timing[0].bpm = 1e8; d.notes = [{ id: 1, type: 'tap', time: 1e9, lane: 0 }, { id: 2, type: 'field' }];
    const e = C.validate(d).filter((i) => i.level === 'error');
    return (c.notes.length === 1 && c.dropped === 6 && c.timing.length === 1 && e.length === 3 && new C.Timing(d.timing).bpmAt(0) === 120) || JSON.stringify([c.notes.length, c.dropped, e]);
  });
  t('[반복] 구간 판정: 그 안의 노트와 tick 만 센다. 테스트 중에 고쳐도 유지된다', () => {
    const c = C.defaultChart();
    c.notes = [500, 1000, 1500, 2000, 2500].map((time, i) => ({ id: i + 1, type: 'tap', time, lane: i % 4 }));
    c.notes.push({ id: 9, type: 'hold', time: 1750, end: 3000, lane: 0 });
    const tm = new C.Timing(c.timing), PJ = window.PlayTest.PlayJudge, j = new PJ(c, tm, 1000, { untilMs: 2000 });
    const ticks = tm.tickTimes(1750, 3000, C.K.TICK_BEAT_FRACTION).filter((x) => x <= 2000).length;
    j.advance(900); const r = j.rebuild(c, tm);
    return (j.notes.length === 3 && j.total === 3 + ticks && r.notes.length === 3 && r.total === j.total) || JSON.stringify([j.notes.length, j.total, ticks, r.total]);
  });

  t('앞부분 자르기: 마디 단위로 당기고 노트는 같은 소리에 남는다', () => {
    const c = C.defaultChart(); c.meta.offset = -30; c.timing = [{ time: 0, bpm: 150 }, { time: 32000, bpm: 100 }];
    c.notes = [{ id: 1, type: 'tap', time: 5000, lane: 0 }, { id: 2, type: 'hold', time: 24000, end: 25000, lane: 1 }, { id: 3, type: 'field', keys: [{ time: 33000, center: 0.5, width: 0.3 }, { time: 34000, center: 0.6, width: 0.3 }] }];
    c.effects = [{ id: 4, type: 'flash', time: 100, duration: 0 }, { id: 5, type: 'flash', time: 24000, duration: 0 }];
    const r = C.trimStart(c, 20135), snd = (time) => time - c.meta.offset, now = (time) => time - r.offset + r.audioMs; // 원본 오디오에서의 위치
    return r.shift === 19200 && r.offset === 935 && r.audioMs === 20165 && r.dropped === 2 && r.notes.length === 2 && r.effects.length === 1 &&
      r.notes[0].time === 4800 && r.notes[0].end === 5800 && now(r.notes[0].time) === snd(24000) && now(r.notes[1].keys[1].time) === snd(34000) &&
      JSON.stringify(r.timing) === JSON.stringify([{ time: 0, bpm: 150 }, { time: 12800, bpm: 100 }]) && c.notes.length === 3 && c.notes[1].time === 24000 || JSON.stringify(r);
  });
  t('앞부분 자르기: BPM 이 바뀐 뒤를 자르면 그 구간의 마디를 쓴다', () => {
    const c = C.defaultChart(); c.timing = [{ time: 0, bpm: 120 }, { time: 7000, bpm: 60 }];
    const r = C.trimStart(c, 11000);
    return r.shift === 11000 && r.offset === 0 && r.audioMs === 11000 && r.timing.length === 1 && r.timing[0].bpm === 60 || JSON.stringify(r);
  });

  document.title = results.every((r) => r.ok) ? 'PASS' : 'FAIL';
  const pre = document.createElement('pre');
  pre.id = 'results';
  pre.textContent = JSON.stringify(results);
  document.body.append(pre);
})();
