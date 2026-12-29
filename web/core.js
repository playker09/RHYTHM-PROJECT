/* RHYTHM-PROJECT 채보 코어: 포맷 상수, 타이밍, 검증, 통계, 직렬화.
 * 기준: PATTERN_TOOL_GUIDE.md / core/chart_loader.gd / core/timing_map.gd / core/game_const.gd
 * DOM에 의존하지 않는다 (tests.html에서 단독으로 검증 가능). */
(function (root) {
  'use strict';

  const K = {
    LANE_COUNT: 4,
    LANE_KEYS: ['A', 'S', 'D', 'F'],
    PERFECT_MS: 35,
    GREAT_MS: 70,
    FLICK_WINDOW_MS: 130,
    FLICK_MIN_SPEED: 1.0,
    FLICK_X_MARGIN: 0.04,
    FLICK_DEFAULT_WIDTH: 0.55, // width 가 없는 플릭의 폭 (게임 GameConst 와 같다)
    FLICK_MIN_WIDTH: 0.1,
    TICK_BEAT_FRACTION: 0.125,
    HOLD_RELEASE_GRACE_MS: 150, // 키를 뗀 뒤 이 시간 안의 hold tick 은 눌린 것으로 친다 (게임 GameConst 와 같다)
    END_PAD_MS: 1500,
    BPM_MAX: 1000,          // 이보다 크면 게임이 잘못 적은 값으로 보고 버린다 (GameConst 와 같다)
    TIME_MAX_MS: 3600000,
    // 게임 코드에 없는 에디터 휴리스틱 (경고 전용)
    FLICK_MIN_GAP_MS: 260,
    FLICK_REVERSE_GAP_MS: 350,
    MAX_CURSOR_SPEED: 3.0,
    FIELD_HAND_LAG_MS: 100, // 필드 길을 따라가는 손이 늦는 정도
    FIELD_GRACE_MS: 150,    // 필드에서 벗어나도 MISS 가 아닌 시간 (게임 Settings.field_grace_ms 기본값)
    LOAD_STEP_MS: 250,      // 손 부담(handLoad)을 재는 간격
    LOAD_WINDOW_MS: 1000,   // 한 번에 보는 길이
    BUSY_LEFT: { EZ: 2, NM: 3, HD: 4 }, // 양손 겹침(busySpans) 기준: 왼손 = 초당 바닥 노트 수
    BUSY_RIGHT: 1,                      //                          오른손 = 초당 공중 움직임
    // 같은 레인에서 이보다 가까운 노트는 같은 노트로 본다 (스냅 없이 찍은 노트를 복붙한 뒤 격자에 또 찍으면 몇 ms 차이로 겹친다).
    // 게임은 한 번 누르면 한 노트만 판정하므로 이런 쌍은 쳐도 하나가 MISS. 20ms = 초당 50연타라 실제 패턴과 겹치지 않는다
    SAME_NOTE_MS: 20,
  };

  /* 연출 효과(채보 JSON 최상위 `effects` 배열). 게임(ChartLoader.parse_effects)이 읽어서 화면에 낸다.
   * 한 항목 = { type, time(ms), duration(ms, 0 = 한 번 터지고 끝), ...종류별 값 }.
   * 종류를 추가/변경하면 게임 쪽 구현과 CLAUDE.md "연출 효과 형식"도 같이 맞춘다. */
  const FX = {
    flash: { name: '발광', short: '발광', color: '#ffd95a', dur: 0, params: { side: 'left', strength: 1 }, opts: { side: ['left', 'right', 'both'] },
      help: 'side = 어느 쪽에서 빛나는지, strength = 세기(0~1)' },
    glitch1: { name: '글리치 1', short: '글리치1', color: '#ff9a5d', dur: 500, params: { strength: 0.5 }, opts: {},
      help: '글리치 1 = 화면이 가로 띠로 계속 떨리고 빨강/파랑으로 번진다 (콤보와 점수는 그대로). strength = 깨지는 정도(0~1)' },
    glitch: { name: '글리치 2', short: '글리치2', color: '#ff5d9e', dur: 500, params: { strength: 0.5 }, opts: {},
      help: '글리치 2 = 박자에 맞춰 콤보와 점수까지 크게 찢어졌다 돌아온다. strength = 깨지는 정도(0~1)' },
    spin: { name: '기어 회전', short: '회전', color: '#5be0c8', dur: 2000, params: { turns: 1, dir: 'cw' }, opts: { dir: ['cw', 'ccw'] },
      help: 'turns = 바퀴 수(1 = 360도), dir = cw 시계 / ccw 반시계. 길이가 길수록 천천히 돈다' },
  };
  const FX_TYPES = Object.keys(FX);

  const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
  const round3 = (v) => Math.round(v * 1000) / 1000;
  const isNum = (v) => typeof v === 'number' && isFinite(v);

  /* ---------------- 타이밍 (TimingMap 과 동일한 규칙) ---------------- */
  class Timing {
    constructor(points) {
      this.pts = (points || [])
        .filter((p) => isNum(p.time) && isNum(p.bpm) && p.bpm > 0 && p.bpm <= K.BPM_MAX)
        .map((p) => ({ time: p.time, bpm: p.bpm }))
        .sort((a, b) => a.time - b.time);
      if (!this.pts.length) this.pts = [{ time: 0, bpm: 120 }];
    }
    _idx(t) {
      let i = 0;
      for (let k = 0; k < this.pts.length; k++) {
        if (this.pts[k].time <= t) i = k; else break;
      }
      return i;
    }
    bpmAt(t) { return this.pts[this._idx(t)].bpm; }
    beatMsAt(t) { return 60000 / this.bpmAt(t); }
    /** (start, end] 구간 tick 시각. 마지막 tick은 항상 end. */
    tickTimes(start, end, frac) {
      const out = [];
      let t = start;
      for (let guard = 0; guard < 1e6; guard++) {
        t += this.beatMsAt(t) * frac;
        if (t >= end - 0.5) break;
        out.push(t);
      }
      out.push(end);
      return out;
    }
    /** 해당 시각이 속한 BPM 구간 { start, end(없으면 Infinity), bpm } */
    segment(t) {
      const i = this._idx(t);
      const next = this.pts[i + 1];
      return {
        start: i === 0 && t < this.pts[0].time ? t : this.pts[i].time,
        end: next ? next.time : Infinity,
        bpm: this.pts[i].bpm,
        index: i,
      };
    }
    /** 구간 시작 기준으로 1/div 음표 그리드에 스냅 (div=4 → 4분음표). */
    snap(t, div) {
      const s = this.segment(t);
      const origin = this.pts[s.index].time;
      const stepMs = (60000 / s.bpm) * (4 / div);
      let r = origin + Math.round((t - origin) / stepMs) * stepMs;
      if (r >= s.end - 1e-6) r = s.end;
      return r;
    }
    /** [t0, t1] 안의 그리드 선. 반환: { t, beat(구간 내 박 번호), strong } */
    gridLines(t0, t1, div) {
      const out = [];
      for (let si = 0; si < this.pts.length; si++) {
        const origin = this.pts[si].time;
        const end = si + 1 < this.pts.length ? this.pts[si + 1].time : Infinity;
        const bpm = this.pts[si].bpm;
        const stepMs = (60000 / bpm) * (4 / div);
        const lo = si === 0 ? t0 : Math.max(t0, origin);
        const hi = Math.min(t1, end);
        if (hi < lo) continue;
        let k = Math.ceil((lo - origin) / stepMs - 1e-9);
        for (let guard = 0; guard < 5000; guard++, k++) {
          const t = origin + k * stepMs;
          if (t > hi + 1e-6) break;
          if (t >= end - 1e-6 && end !== Infinity) break;
          const beatPos = (k * 4) / div; // 구간 시작부터의 박 수
          const onBeat = Math.abs(beatPos - Math.round(beatPos)) < 1e-6;
          out.push({
            t,
            beat: Math.round(beatPos),
            onBeat,
            strong: onBeat && Math.round(beatPos) % 4 === 0,
          });
        }
      }
      return out;
    }
  }

  /* ---------------- 노트 도우미 ---------------- */
  const noteStart = (n) => (n.type === 'field' ? n.keys[0].time : n.time);
  const noteEnd = (n) =>
    n.type === 'hold' ? n.end : n.type === 'field' ? n.keys[n.keys.length - 1].time : n.time;

  /** 같은 레인에서 시작 시각이 K.SAME_NOTE_MS 안쪽인 tap/hold 를 하나만 남기고 지운다
   *  (홀드 > 탭, 긴 홀드 우선, 같으면 먼저 있던 노트). 게임 판정은 한 번 누르면 한 노트만 처리하므로
   *  겹친 나머지는 무조건 MISS 가 된다. 반환: 지운 개수 */
  function dedupeLanes(chart) {
    const isLane = (n) => (n.type === 'tap' || n.type === 'hold') && isNum(n.time) && isNum(n.lane);
    const rank = (n) => (n.type === 'hold' ? 1e9 + (n.end - n.time) : 0);
    const order = new Map(chart.notes.map((n, i) => [n, i]));
    const list = chart.notes.filter(isLane)
      .sort((a, b) => a.lane - b.lane || Math.round(a.time) - Math.round(b.time) || order.get(a) - order.get(b));
    const drop = new Set();
    for (let i = 0; i < list.length;) {
      const head = list[i];
      let best = head, j = i + 1;
      while (j < list.length && list[j].lane === head.lane && Math.round(list[j].time) - Math.round(head.time) < K.SAME_NOTE_MS) {
        const n = list[j++];
        if (rank(n) > rank(best) || (rank(n) === rank(best) && order.get(n) < order.get(best))) best = n;
      }
      for (let k = i; k < j; k++) if (list[k] !== best) drop.add(list[k]);
      i = j;
    }
    if (drop.size) chart.notes = chart.notes.filter((n) => !drop.has(n));
    return drop.size;
  }

  /** 필드 보간 (field_interp 와 동일: 키프레임 사이 선형, 범위 밖은 양 끝값). */
  function fieldAt(note, t) {
    const k = note.keys;
    if (t <= k[0].time) return { center: k[0].center, width: k[0].width };
    const last = k[k.length - 1];
    if (t >= last.time) return { center: last.center, width: last.width };
    for (let i = 0; i < k.length - 1; i++) {
      const a = k[i], b = k[i + 1];
      if (t >= a.time && t <= b.time) {
        const u = b.time === a.time ? 0 : (t - a.time) / (b.time - a.time);
        return { center: a.center + (b.center - a.center) * u, width: a.width + (b.width - a.width) * u };
      }
    }
    return { center: last.center, width: last.width };
  }

  /** 필드의 지직거림 세기 (0~1). 모양만 찢어지고 판정은 키프레임 그대로다. */
  const fieldNoise = (n) => (isNum(n.noise) ? clamp(n.noise, 0, 1) : 0);
  /** 지직거리는 모양: 1 = 잘게 계속 떨림, 2 = 박자에 맞춰 조각나며 튐 (파일에는 1 일 때만 noise_style 을 적는다). */
  const noiseStyle = (n) => (n.noise_style === 1 ? 1 : 2);
  const hash = (a, b, c) => { const v = Math.sin(a * 12.9898 + b * 78.233 + c * 37.719) * 43758.5453; return v - Math.floor(v); };
  /** 글리치가 박자를 타게 하는 계산 { tick: 몇 번째 찢어짐, power: 세기 0~1 }. 게임 glitch_pulse.gd 와 같은 식. */
  function glitchPulse(timing, t) {
    const beatMs = timing.beatMsAt(t), beat = (t - timing.pts[timing._idx(t)].time) / beatMs;
    let div = 1;
    while (beatMs / div >= 140) div *= 2;
    const tick = Math.floor(beat * div), age = ((beat * div - tick) * beatMs) / div, phase = (((tick % div) + div) % div) / div, h = hash(tick, 11, 1);
    const accent = phase === 0 ? 1 : phase === 0.5 ? 0.85 : h < 0.2 ? 0.1 : 0.5 + (h - 0.2) * 0.3;
    return { tick, power: accent * glitchEnvelope(age), age };
  }
  const glitchEnvelope = (age) => (age < 40 ? 1 : age < 72 ? 0.6 : 0.32);
  /** 글리치 2 가 이번 박에 찢는 띠들 [위, 아래, 밀린 거리, 색이 갈라진 거리, 빛줄기 길이, 빛줄기 세기, 찢긴 선이 밝은 자리의 x](화면 비율).
      cy, ry = 콤보가 있는 자리의 가운데 높이와 세로 반지름. 게임 glitch_view.gd 의 cuts 와 같은 식. */
  function glitchCuts(tick, cy, ry) {
    return Array.from({ length: 8 }, (_, i) => {
      const n = (k, lo, hi) => lo + (hi - lo) * hash(i * 10 + k, tick, 21);
      const way = (hash(1, tick, 20) < 0.5 ? 1 : -1) * (i % 2 ? -1 : 1);
      let y, h, dx, split, beam = 0;
      if (i === 0) { y = cy + ry * n(0, -0.35, 0.35); h = ry * n(1, 0.3, 0.6); dx = n(2, 0.02, 0.045); split = 0.006; }
      else if (i <= 4) { y = cy + ry * n(0, -0.9, 0.9); h = n(1, 0.004, 0.013); dx = n(2, 0.015, 0.07); split = n(3, 0.006, 0.016); beam = way * n(4, 0.18, 0.48); }
      else if (i === 5) { y = n(0, 0.33, 0.5); h = n(1, 0.015, 0.06); dx = n(2, 0.018, 0.04); split = 0.009; }
      else if (i === 6) { y = n(0, 0.5, 0.8); h = n(1, 0.005, 0.018); dx = n(2, 0.008, 0.016); split = 0.006; }
      else { y = n(0, 0.83, 0.97); h = n(1, 0.015, 0.05); dx = n(2, 0.02, 0.06); split = 0.012; }
      return [y - h / 2, y + h / 2, way * dx, split, beam, n(5, 0.8, 1), n(6, 0.25, 0.75)];
    });
  }
  /** 곡 시간 t 의 연출 값 { flashL, flashR, glitch1, glitch(= 글리치 2), glitchT(글리치 2 가 시작된 지 몇 ms), spin(라디안, + = 화면에서 반시계) }.
      게임 effect_track.gd 와 같은 식. */
  function fxSample(effects, t) {
    const out = { flashL: 0, flashR: 0, glitch1: 0, glitch: 0, glitchT: 0, spin: 0 };
    for (const f of effects || []) {
      const spec = FX[f.type], u = t - f.time;
      if (!spec || !(u >= 0)) continue;
      const v = (k) => (typeof f[k] === typeof spec.params[k] ? f[k] : spec.params[k]), dur = isNum(f.duration) ? Math.max(0, f.duration) : spec.dur;
      if (f.type === 'flash') {
        const r = u <= dur ? 1 : clamp(1 - (u - dur) / 450, 0, 1), p = r * r * clamp(v('strength'), 0, 1);
        if (v('side') !== 'right') out.flashL = Math.max(out.flashL, p);
        if (v('side') !== 'left') out.flashR = Math.max(out.flashR, p);
      } else if (f.type === 'spin') {
        const p = u / Math.max(dur, 1);
        if (p < 1) out.spin += (v('dir') === 'ccw' ? 1 : -1) * v('turns') * Math.PI * 2 * p * p * (3 - 2 * p);
      } else {
        const span = Math.max(dur, 120);
        if (u >= span) continue;
        const e = clamp((u / span - 0.8) / 0.2, 0, 1), g = clamp(v('strength'), 0, 1) * (1 - e * e * (3 - 2 * e));
        if (g > out[f.type]) { out[f.type] = g; if (f.type === 'glitch') out.glitchT = u; }
      }
    }
    return out;
  }
  /** 모양 1 의 조각들 [시작, 끝, 시작 왼쪽, 시작 오른쪽, 끝 왼쪽, 끝 오른쪽]. now = 곡 시간. 게임 field_tears.gd 의 sample_1 과 같은 식. */
  function fieldTears1(n, t0, t1, now) {
    const MS = 20, out = [], noise = fieldNoise(n), start = n.keys[0].time;
    for (let i = Math.floor((t0 - start) / MS); i < Math.ceil((t1 - start) / MS); i++) {
      const a = Math.max(t0, start + i * MS), b = Math.min(t1, start + (i + 1) * MS);
      if (b <= a) continue;
      const k = i - (hash(i, 0, 1) < 0.4 ? 1 : 0), step = Math.floor(now / 70 + hash(k, 0, 2)), luck = hash(k, step, 3);
      if (luck < 0.12 * noise) continue; // 빠진 조각
      if (luck > 0.3 + 0.45 * noise) { // 멀쩡한 조각
        const p = fieldAt(n, a), q = fieldAt(n, b);
        out.push([a, b, p.center - p.width / 2, p.center + p.width / 2, q.center - q.width / 2, q.center + q.width / 2]);
        continue;
      }
      const at = fieldAt(n, (a + b) / 2), reach = 0.32 * noise * (hash(k, step, 4) > 0.75 ? 1 : 0.4);
      const l = at.center - at.width / 2 + (hash(k, step, 5) * 2 - 1.2) * reach;
      const r = Math.max(l + 0.03, at.center + at.width / 2 - (hash(k, step, 6) * 2 - 1.2) * reach);
      out.push([a, b, l, r, l, r]);
    }
    return out;
  }
  const TEAR_CUTS = [[4], [3, 1], [1, 3], [2, 2], [2, 1, 1], [1, 2, 1]];
  /** 지직거리는 필드를 이루는 조각들 [시작, 끝, 시작 왼쪽, 시작 오른쪽, 끝 왼쪽, 끝 오른쪽, 밀린 거리, 조각 안의 시작/끝 위치(0~1), 빛줄기 길이].
      pulse = glitchPulse(). 게임 field_tears.gd 와 같은 식. */
  function fieldTears(n, t0, t1, pulse) {
    const CELL = 30, REACH = 0.3, out = [], noise = fieldNoise(n), start = n.keys[0].time, tick = pulse.tick, power = noise * Math.max(pulse.power, 0.3);
    for (let b = Math.floor((t0 - start) / (CELL * 4)); b < Math.ceil((t1 - start) / (CELL * 4)); b++) {
      let k = b * 4;
      for (const c of TEAR_CUTS[Math.floor(hash(b, tick, 1) * TEAR_CUTS.length)]) {
        const id = k, from = start + k * CELL, to = from + c * CELL;
        k += c;
        if (Math.min(to, t1) <= Math.max(from, t0)) continue;
        const luck = hash(id, tick, 2);
        if (luck < 0.1 * noise) continue; // 빠진 조각
        let shift = 0, grow = 0, streak = 0;
        if (luck < 0.25 + 0.6 * noise) {
          shift = (0.25 + 0.75 * hash(id, tick, 4)) * REACH * power;
          if (c === 1) { // 얇은 조각은 더 멀리 튀고 넓어지며 빛줄기가 새어 나온다
            grow = hash(id, tick, 5) * 0.12 * power; shift *= 1.35;
            streak = (0.3 + 0.7 * hash(id, tick, 6)) * 0.45 * power;
          }
          if (hash(id, tick, 3) < 0.5) shift = -shift;
        }
        // 안에 키프레임이 있으면 거기서 꺾이도록 나눠 넣는다
        const end = Math.min(to, t1);
        let t = Math.max(from, t0);
        for (const next of [...n.keys.map((q) => q.time), end]) {
          if (next <= t || next > end) continue;
          const p = fieldAt(n, t), q = fieldAt(n, next), hp = p.width / 2 + grow, hq = q.width / 2 + grow;
          out.push([t, next, p.center + shift - hp, p.center + shift + hp, q.center + shift - hq, q.center + shift + hq, shift, (t - from) / (to - from), (next - from) / (to - from), streak]);
          t = next;
        }
      }
    }
    return out;
  }

  /* ---------------- 채보 객체 ---------------- */
  let _id = 1;
  const newId = () => _id++;

  function defaultChart() {
    return {
      meta: { title: '', artist: '', audio: '', offset: 0, level: 1, difficulty: 'NM' },
      timing: [{ time: 0, bpm: 120 }],
      notes: [],
      effects: [],
      extra: {},
    };
  }

  /** 파일에서 읽은 JSON → 에디터 내부 표현 (알 수 없는 최상위 키는 extra 로 보존). */
  function fromJSON(obj) {
    const c = defaultChart();
    if (!obj || typeof obj !== 'object' || Array.isArray(obj)) return c;
    const { meta, timing, notes, effects, ...extra } = obj;
    c.effects = (Array.isArray(effects) ? effects : [])
      .filter((f) => f && typeof f === 'object')
      .map((f) => Object.assign({}, f, { id: newId() }));
    c.meta = Object.assign(c.meta, meta || {});
    c.timing = Array.isArray(timing) && timing.length
      ? timing.filter((p) => p && isNum(+p.time) && isNum(+p.bpm)).map((p) => ({ time: +p.time, bpm: +p.bpm }))
      : c.timing;
    if (!c.timing.length) c.timing = [{ time: 0, bpm: 120 }];
    c.timing.sort((a, b) => a.time - b.time);
    const at = (v) => isNum(v) && Math.abs(v) <= K.TIME_MAX_MS;
    const usable = (n) => n && typeof n === 'object' && // 시각을 알 수 없는 노트는 화면에 놓을 수 없다 (게임도 버린다)
      (n.type === 'field' ? Array.isArray(n.keys) && n.keys.length > 0 && n.keys.every((k) => k && at(k.time)) : at(n.time) && (n.type !== 'hold' || at(n.end)));
    const list = Array.isArray(notes) ? notes : [];
    c.notes = list.filter(usable)
      .map((n) => Object.assign({}, n, { id: newId() }));
    c.extra = extra;
    c.dropped = list.length - c.notes.length; // 읽을 수 없어서 뺀 노트 수 (알림용. 저장하지 않는다)
    return c;
  }

  /** 저장용 객체. 시간은 정수 ms, 노트/필드 키 정렬, 에디터 전용 id 제거. */
  function toJSON(chart) {
    const r = Math.round;
    const notes = chart.notes.map((n) => {
      const { id, ...o } = n;
      if (o.type === 'tap') { o.time = r(o.time); o.lane = r(o.lane); }
      else if (o.type === 'hold') { o.time = r(o.time); o.end = r(o.end); o.lane = r(o.lane); }
      else if (o.type === 'flick') { o.time = r(o.time); o.x = round3(o.x); if (o.width !== undefined) o.width = round3(o.width); }
      else if (o.type === 'field') {
        o.keys = o.keys
          .map((k) => ({ time: r(k.time), center: round3(k.center), width: round3(k.width) }))
          .sort((a, b) => a.time - b.time);
        if (isNum(o.noise) && o.noise > 0) o.noise = round3(clamp(o.noise, 0, 1)); else delete o.noise;
        if (!o.noise || o.noise_style !== 1) delete o.noise_style; // 2 가 기본
      }
      return o;
    });
    notes.sort((a, b) => noteStart(a) - noteStart(b));
    const meta = Object.assign({}, chart.meta, {
      offset: r(+chart.meta.offset || 0),
      level: r(+chart.meta.level || 0),
    });
    const timing = chart.timing
      .map((p) => ({ time: r(p.time), bpm: p.bpm }))
      .sort((a, b) => a.time - b.time);
    // 연출 효과: 있을 때만 쓴다 (없는 채보 파일은 예전과 똑같이 저장된다)
    const effects = (chart.effects || []).map((f) => {
      const { id, ...o } = f;
      o.time = r(+o.time || 0); o.duration = Math.max(0, r(+o.duration || 0));
      return o;
    }).sort((a, b) => a.time - b.time);
    return Object.assign({ meta, timing, notes }, effects.length ? { effects } : {}, chart.extra || {});
  }

  /** 필드 길을 0.1초 늦게, 정해진 빠르기 안에서 따라가는 손이 놓치는(= MISS 가 뜨는) 구간들. 가까운 것은 하나로 묶는다.
   *  반환: [{ t(벗어난 시각), end, from, to(그 사이 길의 중심), lost(놓친 시간 ms) }] */
  function fieldLosses(note) {
    const STEP = 5, out = [], t0 = noteStart(note), t1 = noteEnd(note);
    let x = note.keys[0].center, since = null;
    const close = (t) => {
      if (since != null && t - since > K.FIELD_GRACE_MS) {
        const last = out[out.length - 1], lost = t - since - K.FIELD_GRACE_MS;
        if (last && since - last.end < 500) { last.end = t; last.lost += lost; }
        else out.push({ t: since, end: t, from: fieldAt(note, Math.max(t0, since - STEP)).center, to: fieldAt(note, Math.min(t1, since + K.FIELD_GRACE_MS)).center, lost });
      }
      since = null;
    };
    for (let t = t0; t <= t1; t += STEP) {
      const goal = fieldAt(note, Math.max(t0, t - K.FIELD_HAND_LAG_MS)).center, max = K.MAX_CURSOR_SPEED * STEP / 1000;
      x += clamp(goal - x, -max, max);
      const a = fieldAt(note, t);
      if (Math.abs(x - a.center) <= a.width / 2 + 1e-6) close(t);
      else if (since == null) since = t;
    }
    close(t1);
    return out;
  }

  /** 곡 전체의 손 부담을 K.LOAD_STEP_MS 간격으로 잰다. 각 값은 그 시각 앞뒤 0.5초(K.LOAD_WINDOW_MS)를 본 것.
   *  left = 초당 바닥 노트 수. right = 초당 공중 움직임: 플릭 하나 = 1, 필드를 따라 화면 폭의 1/4 을 움직이면 1.
   *  필드 안에 머물 수 있으면 움직이지 않은 것으로 친다 (넓은 필드가 조금 흔들리는 것은 부담이 아니다).
   *  반환: { step, left: Float32Array, right: Float32Array, maxLeft, maxRight, L, R(칸마다 센 값) } */
  function handLoad(chart, endMs) {
    const step = K.LOAD_STEP_MS, n = Math.max(1, Math.ceil(endMs / step) + 1), L = new Float32Array(n), R = new Float32Array(n);
    const put = (a, t, v) => { const i = Math.floor(t / step); if (i >= 0 && i < n) a[i] += v; };
    for (const o of chart.notes) {
      if ((o.type === 'tap' || o.type === 'hold') && isNum(o.time)) put(L, o.time, 1);
      else if (o.type === 'flick' && isNum(o.time)) put(R, o.time, 1);
      else if (o.type === 'field' && Array.isArray(o.keys) && o.keys.length > 1) {
        let x = o.keys[0].center;
        for (let t = noteStart(o), e = noteEnd(o); t <= e; t += 20) {
          const a = fieldAt(o, t), w = a.width / 2, nx = clamp(x, a.center - w, a.center + w);
          if (nx !== x) { put(R, t, Math.abs(nx - x) * 4); x = nx; }
        }
      }
    }
    // i 번째 값 = [i*step - 창/2, i*step + 창/2) 의 합을 초당으로
    const half = K.LOAD_WINDOW_MS / 2 / step, perSec = 1000 / K.LOAD_WINDOW_MS;
    const smooth = (a) => { const o = new Float32Array(n); for (let i = 0; i < n; i++) { let v = 0; for (let j = Math.max(0, i - half); j < Math.min(n, i + half); j++) v += a[j]; o[i] = v * perSec; } return o; };
    const left = smooth(L), right = smooth(R), top = (a) => a.reduce((m, v) => Math.max(m, v), 0);
    return { step, left, right, maxLeft: top(left), maxRight: top(right), L, R };
  }

  /** 왼손이 바쁘게 치는 도중에 오른손도 움직여야 하는 구간들: [{ start, end, left(가장 높은 값), right }].
   *  바닥이 끝나고 공중이 이어받는 자리(왼손 노트가 앞뒤 한쪽에만 있다)는 넣지 않는다. 1초 안에 다시 이어지면 하나로 묶는다. */
  function busySpans(load, diff) {
    const out = [], minLeft = K.BUSY_LEFT[diff] || K.BUSY_LEFT.NM;
    const any = (a, i, j) => { for (let k = Math.max(0, i); k < Math.min(a.length, j); k++) if (a[k] > 0) return true; return false; };
    for (let i = 0; i < load.left.length; i++) {
      if (load.left[i] < minLeft - 1e-3 || load.right[i] < K.BUSY_RIGHT - 1e-3) continue;
      if (!any(load.R, i - 1, i + 1) || !any(load.L, i - 2, i) || !any(load.L, i, i + 2)) continue;
      const t = i * load.step, last = out[out.length - 1];
      if (last && t - last.end <= 1000) { last.end = t; last.left = Math.max(last.left, load.left[i]); last.right = Math.max(last.right, load.right[i]); }
      else out.push({ start: t, end: t, left: load.left[i], right: load.right[i] });
    }
    for (const s of out) { s.start = Math.max(0, s.start - load.step); s.end += load.step; }
    return out;
  }

  /* ---------------- 검증 ---------------- */
  /** 반환: [{ level:'error'|'warn'|'info', msg, t, ids }]. error 가 있으면 저장 불가. */
  function validate(chart, opts) {
    opts = opts || {};
    const out = [];
    const add = (level, msg, t, ids) => out.push({ level, msg, t: t == null ? null : t, ids: ids || [] });
    const R = Math.round;
    const fmt = (ms) => `${(ms / 1000).toFixed(3)}s`;

    // timing
    if (!chart.timing.length) add('error', 'BPM(timing)이 하나도 없습니다. 최소 1개(time 0) 필요');
    chart.timing.forEach((p, i) => {
      if (!isNum(p.time) || !isNum(p.bpm) || !(p.bpm > 0 && p.bpm <= K.BPM_MAX)) add('error', `BPM #${i + 1}: time/bpm 이 올바르지 않습니다 (bpm 은 0 보다 크고 ${K.BPM_MAX} 이하)`);
    });
    if (chart.timing.length && chart.timing[0].time !== 0) add('warn', '첫 BPM 의 time 이 0 이 아닙니다 (권장: 0)');
    for (let i = 1; i < chart.timing.length; i++) {
      if (R(chart.timing[i].time) === R(chart.timing[i - 1].time)) add('warn', `BPM 시각 중복: ${fmt(chart.timing[i].time)}`, chart.timing[i].time);
    }

    for (const n of chart.notes) if ((n.type !== 'field' || (Array.isArray(n.keys) && n.keys.length)) && Math.abs(noteEnd(n)) > K.TIME_MAX_MS) add('error', `${n.type}: 시각이 한 시간을 넘습니다 (잘못 입력?)`, null, [n.id]);

    const timing = new Timing(chart.timing);
    const lanes = Array.from({ length: K.LANE_COUNT }, () => []);
    const fields = [];
    const flicks = [];

    for (const n of chart.notes) {
      const where = `${n.type} @${isNum(n.time) ? fmt(noteStart(n)) : '?'}`;
      if (n.type === 'tap' || n.type === 'hold') {
        if (!isNum(n.time)) { add('error', `${n.type}: time 이 없습니다`, null, [n.id]); continue; }
        if (!Number.isInteger(n.lane) || n.lane < 0 || n.lane >= K.LANE_COUNT) { add('error', `${where}: lane 은 0~3 정수`, n.time, [n.id]); continue; }
        if (n.type === 'hold' && !(isNum(n.end) && R(n.end) > R(n.time))) { add('error', `${where}: hold 는 end > time 이어야 합니다`, n.time, [n.id]); continue; }
        if (n.time < 0) add('warn', `${where}: 음수 시간`, n.time, [n.id]);
        lanes[n.lane].push(n);
      } else if (n.type === 'flick') {
        if (!isNum(n.time)) { add('error', 'flick: time 이 없습니다', null, [n.id]); continue; }
        if (!(isNum(n.x) && n.x >= 0 && n.x <= 1)) add('error', `${where}: x 는 0~1`, n.time, [n.id]);
        if (n.dir !== 'left' && n.dir !== 'right') add('error', `${where}: dir 은 left/right`, n.time, [n.id]);
        if (n.width !== undefined && !(isNum(n.width) && n.width >= K.FLICK_MIN_WIDTH && n.width <= 1)) add('error', `${where}: width 는 ${K.FLICK_MIN_WIDTH}~1`, n.time, [n.id]);
        if (n.time < 0) add('warn', `${where}: 음수 시간`, n.time, [n.id]);
        flicks.push(n);
      } else if (n.type === 'field') {
        if (!Array.isArray(n.keys) || n.keys.length < 2) { add('error', 'field: 키프레임이 2개 이상 필요합니다', null, [n.id]); continue; }
        let ok = true;
        n.keys.forEach((k, i) => {
          if (!isNum(k.time)) { add('error', `field 키 #${i + 1}: time 이 없습니다`, null, [n.id]); ok = false; return; }
          if (!(isNum(k.center) && k.center >= 0 && k.center <= 1)) { add('error', `field @${fmt(k.time)}: center 는 0~1`, k.time, [n.id]); ok = false; }
          if (!(isNum(k.width) && k.width >= 0 && k.width <= 1)) { add('error', `field @${fmt(k.time)}: width 는 0~1`, k.time, [n.id]); ok = false; }
          else if (k.width === 0) add('warn', `field @${fmt(k.time)}: width 0 (영역이 없음)`, k.time, [n.id]);
          if (i > 0 && R(k.time) <= R(n.keys[i - 1].time)) { add('error', `field @${fmt(k.time)}: 키프레임 시간은 엄격히 오름차순이어야 합니다`, k.time, [n.id]); ok = false; }
        });
        if (n.keys[0].time < 0) add('warn', `field @${fmt(n.keys[0].time)}: 음수 시간`, n.keys[0].time, [n.id]);
        if (ok) fields.push(n);
      } else {
        add('error', `알 수 없는 노트 종류: ${n.type}`, n.time, [n.id]);
      }
    }

    // 같은 레인 tap/hold 겹침 (오류: 게임은 한 번 누르면 한 노트만 판정하므로 나머지가 MISS 로 뜬다)
    lanes.forEach((list, lane) => {
      list.sort((a, b) => a.time - b.time);
      for (let i = 1; i < list.length; i++) {
        const prev = list[i - 1], cur = list[i];
        const gap = R(cur.time) - R(noteEnd(prev));
        if (gap < K.SAME_NOTE_MS) {
          const how = gap <= 0 ? '겹칩니다' : `${gap}ms 차이로 겹칩니다 (스냅 밖 노트?)`;
          add('error', `레인 ${K.LANE_KEYS[lane]}: ${prev.type}(${fmt(prev.time)})와 ${cur.type}(${fmt(cur.time)})가 ${how} — 게임에서 쳐도 MISS 가 뜹니다`, cur.time, [prev.id, cur.id]);
        }
      }
    });

    // 필드끼리 겹침 (에러)
    fields.sort((a, b) => noteStart(a) - noteStart(b));
    for (let i = 1; i < fields.length; i++) {
      if (R(noteStart(fields[i])) <= R(noteEnd(fields[i - 1]))) {
        add('error', `field 끼리 시간이 겹칩니다 (${fmt(noteStart(fields[i - 1]))}~${fmt(noteEnd(fields[i - 1]))} / ${fmt(noteStart(fields[i]))}~)`, noteStart(fields[i]), [fields[i - 1].id, fields[i].id]);
      }
    }

    // 필드 첫 center 도달 가능성 (휴리스틱)
    let curX = 0.5, curT = 0;
    for (const f of fields) {
      const gap = (noteStart(f) - curT) / 1000;
      const dist = Math.abs(f.keys[0].center - curX);
      if (dist > 0.25 && (gap <= 0 || dist / gap > K.MAX_CURSOR_SPEED)) {
        add('warn', `field @${fmt(noteStart(f))}: 직전 위치(${curX.toFixed(2)})에서 첫 center(${f.keys[0].center.toFixed(2)})까지 ${gap.toFixed(2)}s — 도달하기 어려울 수 있음`, noteStart(f), [f.id]);
      }
      curX = f.keys[f.keys.length - 1].center;
      curT = noteEnd(f);
    }

    // 필드 안에서 길이 순간이동하거나 너무 빨리 꺾이는 곳 (휴리스틱)
    for (const f of fields) {
      if (f.keys.some((k) => !isNum(k.width) || !isNum(k.center))) continue;
      for (const l of fieldLosses(f)) add('warn', `field @${fmt(l.t)}: 길이 ${l.from.toFixed(2)} → ${l.to.toFixed(2)} 로 너무 빨리 움직여 따라가다 놓치기 쉽습니다 (${fmt(l.t)}~${fmt(l.end)})`, l.t, [f.id]);
    }

    // flick: 필드 안 배치 / 간격 / 방향 급변
    flicks.sort((a, b) => a.time - b.time);
    for (const fl of flicks) {
      const host = fields.find((f) => fl.time >= noteStart(f) && fl.time <= noteEnd(f));
      if (!host) add('info', `flick @${fmt(fl.time)}: 같은 시각의 field 영역 밖에 있습니다 (동작은 하지만 의도된 패턴이 아님)`, fl.time, [fl.id]);
      else {
        const a = fieldAt(host, fl.time);
        if (Math.abs(fl.x - a.center) > a.width / 2 + K.FLICK_X_MARGIN) {
          add('info', `flick @${fmt(fl.time)}: x(${fl.x.toFixed(2)})가 그 시각 field 영역(중심 ${a.center.toFixed(2)})에서 벗어났습니다`, fl.time, [fl.id]);
        }
      }
    }
    for (let i = 1; i < flicks.length; i++) {
      const a = flicks[i - 1], b = flicks[i];
      const gap = b.time - a.time;
      if (gap < K.FLICK_MIN_GAP_MS) add('warn', `flick 간격 ${R(gap)}ms (${fmt(a.time)}→${fmt(b.time)}): 판정 창 ±${K.FLICK_WINDOW_MS}ms 가 겹쳐 치기 어렵습니다`, b.time, [a.id, b.id]);
      else if (a.dir !== b.dir && gap < K.FLICK_REVERSE_GAP_MS) add('warn', `flick 방향 급변 ${R(gap)}ms (${fmt(a.time)}→${fmt(b.time)})`, b.time, [a.id, b.id]);
    }

    // 연출 효과
    for (const f of chart.effects || []) {
      if (!isNum(f.time) || f.time < 0) add('error', `연출 ${f.type}: time 이 올바르지 않습니다`, null, []);
      else if (!FX[f.type]) add('warn', `연출 @${fmt(f.time)}: 툴이 모르는 종류 "${f.type}" (파일에는 그대로 남습니다)`, f.time, []);
      if (f.duration != null && !(isNum(f.duration) && f.duration >= 0)) add('error', `연출 ${f.type} @${isNum(f.time) ? fmt(f.time) : '?'}: duration 은 0 이상`, isNum(f.time) ? f.time : null, []);
    }

    if (opts.durationMs && chart.notes.length) {
      const end = chart.notes.reduce((m, n) => Math.max(m, noteEnd(n)), 0);
      if (end > opts.durationMs + (+chart.meta.offset || 0)) add('warn', `마지막 노트(${fmt(end)})가 오디오 길이(${fmt(opts.durationMs + (+chart.meta.offset || 0))})를 넘습니다`, end);
    }
    if (!chart.notes.length) add('info', '노트가 없습니다');
    if (!chart.meta.audio) add('warn', 'meta.audio 가 비어 있습니다');
    if (!chart.meta.title) add('info', 'meta.title 이 비어 있습니다 (선곡 화면에는 폴더명이 표시됨)');
    return out;
  }

  /* ---------------- 통계 (가이드 5절) ---------------- */
  function stats(chart) {
    const timing = new Timing(chart.timing);
    const s = { tap: 0, hold: 0, flick: 0, field: 0, judgments: 0, holdTicks: 0, fieldTicks: 0, endTime: 0, notes: chart.notes.length, effects: (chart.effects || []).length };
    for (const n of chart.notes) {
      if (n.type === 'tap' && isNum(n.time)) { s.tap++; s.judgments += 1; }
      else if (n.type === 'flick' && isNum(n.time)) { s.flick++; s.judgments += 1; }
      else if (n.type === 'hold' && isNum(n.time) && isNum(n.end) && n.end > n.time) {
        s.hold++;
        const t = timing.tickTimes(n.time, n.end, K.TICK_BEAT_FRACTION).length;
        s.holdTicks += t; s.judgments += 1 + t;
      } else if (n.type === 'field' && Array.isArray(n.keys) && n.keys.length >= 2) {
        s.field++;
        const t = timing.tickTimes(n.keys[0].time, n.keys[n.keys.length - 1].time, K.TICK_BEAT_FRACTION).length;
        s.fieldTicks += t; s.judgments += t;
      } else continue;
      s.endTime = Math.max(s.endTime, noteEnd(n));
    }
    s.gameEnd = s.notes ? s.endTime + K.END_PAD_MS : 0;
    return s;
  }

  /* ---------------- osu!mania 채보(.osu) 불러오기: 4키의 일반/롱노트만 가져온다 ---------------- */
  /** .osu 글 → { title, artist, version, points: [{time, bpm}], notes: [{type, time, end?, lane}] } (시간 = 오디오 시각 ms).
   *  못 쓰는 파일이면 Error 를 던진다 (메시지를 그대로 보여 준다). */
  function parseOsu(text) {
    const sec = {}, kv = {};
    let cur = '';
    for (const raw of String(text).split(/\r?\n/)) {
      const line = raw.trim(), m = /^\[(\w+)\]$/.exec(line);
      if (m) { cur = m[1]; sec[cur] = sec[cur] || []; continue; }
      if (!cur || !line || line.startsWith('//')) continue;
      sec[cur].push(line);
      if (cur !== 'TimingPoints' && cur !== 'HitObjects') { const i = line.indexOf(':'); if (i > 0) kv[line.slice(0, i).trim()] = line.slice(i + 1).trim(); }
    }
    if (!sec.HitObjects) throw new Error('.osu 채보 파일이 아닙니다 (HitObjects 없음)');
    if (+kv.Mode !== 3) throw new Error('osu!mania 채보가 아닙니다 (건반형만 불러올 수 있습니다)');
    if (Math.round(+kv.CircleSize) !== K.LANE_COUNT) throw new Error(`${kv.CircleSize}키 채보입니다. 4키만 불러올 수 있습니다`);
    const points = (sec.TimingPoints || []).map((l) => l.split(',').map(Number))
      .filter((p) => isNum(p[0]) && p[1] > 0 && isFinite(p[1]) && (p[6] === undefined || p[6] === 1)) // 음수 = 스크롤 속도 변화라 박자가 아니다
      .map((p) => ({ time: p[0], bpm: Math.round(60000000 / p[1]) / 1000 }))
      .sort((a, b) => a.time - b.time)
      .filter((p, i, a) => i === 0 || p.bpm !== a[i - 1].bpm); // 같은 BPM 을 다시 적은 줄은 필요 없다
    if (!points.length) throw new Error('BPM 정보가 없는 .osu 파일입니다');
    const notes = [];
    for (const l of sec.HitObjects) {
      const a = l.split(','), x = +a[0], time = +a[2], kind = +a[3];
      if (!isNum(x) || !isNum(time) || !isNum(kind)) continue;
      const lane = clamp(Math.floor((x * K.LANE_COUNT) / 512), 0, K.LANE_COUNT - 1);
      const end = kind & 128 ? parseFloat(a[5]) : NaN;
      notes.push(end > time ? { type: 'hold', time, end, lane } : { type: 'tap', time, lane });
    }
    if (!notes.length) throw new Error('노트가 없는 .osu 파일입니다');
    notes.sort((a, b) => a.time - b.time || a.lane - b.lane);
    return { title: kv.TitleUnicode || kv.Title || '', artist: kv.ArtistUnicode || kv.Artist || '', version: kv.Version || '', points, notes };
  }

  /** parseOsu 결과를 우리 채보의 곡 시간으로 옮긴다.
   *  opts.shift = 소리에 맞추려고 더할 ms. opts.useTiming = true 면 BPM/offset 도 파일 것을 쓰고, 아니면 지금 채보의 박자선에 맞춰 옮긴다.
   *  반환: { notes, timing, offset, move(노트를 소리 기준으로 옮긴 ms), sameBpm, dropped } */
  function convertOsu(osu, chart, opts) {
    const p0 = osu.points[0], bar = 240000 / p0.bpm, mod = (v, m) => ((v % m) + m) % m;
    const curOff = +chart.meta.offset || 0;
    const cur = new Timing(chart.timing);
    const sameBpm = osu.points.length === 1 && cur.pts.length === 1 && Math.abs(cur.pts[0].bpm - p0.bpm) < 0.02;
    let timing = chart.timing, offset = curOff, toSong, move = opts.shift || 0, grid = null;
    if (opts.useTiming) {
      const base = mod(p0.time, bar); // 곡 시간 0 = 마디 첫 박
      offset = -Math.round(base + move);
      timing = osu.points.map((p, i) => ({ time: i ? Math.round(p.time - base) : 0, bpm: p.bpm }));
      toSong = (t) => t - base;
      grid = new Timing(timing);
    } else {
      if (sameBpm) { // 파일의 박을 지금 박자선에서 가장 가까운 박으로
        const beat = 60000 / p0.bpm;
        move = mod(cur.pts[0].time - curOff - p0.time + beat / 2, beat) - beat / 2;
        grid = cur;
      }
      toSong = (t) => t + curOff + move;
    }
    // .osu 시각은 정수로 잘려 있다: 박을 48등분한 자리에서 몇 ms 안이면 정확한 자리로
    const fix = (t) => { if (!grid) return Math.round(t); const g = grid.snap(t, 192); return Math.round(Math.abs(g - t) <= 2.5 ? g : t); };
    const lanes = Array.from({ length: K.LANE_COUNT }, () => []);
    let dropped = 0;
    for (const n of osu.notes) {
      const o = { type: n.type, time: fix(toSong(n.time)), lane: n.lane };
      if (n.type === 'hold') o.end = fix(toSong(n.end));
      const list = lanes[n.lane], prev = list[list.length - 1];
      if (o.time < 0 || (prev && o.time - prev.time < K.SAME_NOTE_MS)) { dropped++; continue; }
      if (prev && prev.type === 'hold' && o.time - prev.end < 60) prev.end = o.time - 60; // 손을 뗄 틈이 없는 홀드는 조금 일찍 끝낸다
      list.push(o);
    }
    const notes = lanes.flat().map((n) => (n.type === 'hold' && n.end - n.time < 60 ? { type: 'tap', time: n.time, lane: n.lane } : n))
      .sort((a, b) => a.time - b.time || a.lane - b.lane);
    return { notes, timing, offset, move, sameBpm, dropped };
  }

  /** 곡 시간 cur 앞의 노래를 잘라내고 거기서 시작하게 할 때의 채보. 박자선과 노트가 노래에 그대로 붙어 있도록 마디 단위로 당긴다.
   *  반환: { audioMs(오디오에서 잘라낼 길이), offset, shift(노트를 당긴 ms), timing, notes, effects, dropped(잘린 구간에서 시작해 빠지는 노트와 연출 수) } */
  function trimStart(chart, cur) {
    const off = +chart.meta.offset || 0, tm = new Timing(chart.timing), i = tm._idx(cur), p = tm.pts[i], bar = 240000 / p.bpm;
    const shift = p.time + Math.floor((cur - p.time) / bar + 1e-9) * bar;
    const offset = Math.round(cur - shift) + 0, move = (t) => Math.max(0, t - shift);
    const effects = chart.effects || [], after = (t) => t >= cur - 0.5;
    const notes = chart.notes.filter((n) => after(noteStart(n))).map((n) => {
      if (n.type === 'field') return Object.assign({}, n, { keys: n.keys.map((k) => Object.assign({}, k, { time: move(k.time) })) });
      return Object.assign({}, n, { time: move(n.time) }, n.type === 'hold' ? { end: move(n.end) } : {});
    });
    const fx = effects.filter((f) => after(f.time)).map((f) => Object.assign({}, f, { time: move(f.time) }));
    return {
      audioMs: offset + shift - off, offset, shift, notes, effects: fx,
      timing: [{ time: 0, bpm: p.bpm }, ...tm.pts.slice(i + 1).map((q) => ({ time: q.time - shift, bpm: q.bpm }))],
      dropped: chart.notes.length - notes.length + effects.length - fx.length,
    };
  }

  /** 플릭의 폭 (0~1). 채보에 없으면 기본값. */
  const flickWidth = (n) => (isNum(n.width) ? n.width : K.FLICK_DEFAULT_WIDTH);

  /** 디코딩한 소리를 16비트 WAV 로 (재생용). 비트레이트가 바뀌는 mp3 는 브라우저가 중간 위치를 어림잡아 찾아서
   *  곡 중간부터 틀면 수백 ms 어긋난다. WAV 는 위치가 정확하다. */
  function wavBytes(channels, sampleRate) {
    const nc = channels.length, len = channels[0].length, size = len * nc * 2, buf = new ArrayBuffer(44 + size), v = new DataView(buf);
    const text = (at, s) => { for (let i = 0; i < s.length; i++) v.setUint8(at + i, s.charCodeAt(i)); };
    text(0, 'RIFF'); v.setUint32(4, 36 + size, true); text(8, 'WAVEfmt '); v.setUint32(16, 16, true); v.setUint16(20, 1, true); v.setUint16(22, nc, true);
    v.setUint32(24, sampleRate, true); v.setUint32(28, sampleRate * nc * 2, true); v.setUint16(32, nc * 2, true); v.setUint16(34, 16, true); text(36, 'data'); v.setUint32(40, size, true);
    const out = new Int16Array(buf, 44);
    for (let c = 0; c < nc; c++) { const d = channels[c]; for (let i = 0, j = c; i < len; i++, j += nc) out[j] = Math.max(-1, Math.min(1, d[i])) * 32767; }
    return buf;
  }

  root.Core = { K, FX, FX_TYPES, Timing, clamp, round3, isNum, noteStart, noteEnd, fieldAt, fieldLosses, handLoad, busySpans, hash, fieldNoise, noiseStyle, glitchPulse, glitchEnvelope, glitchCuts, fxSample, fieldTears, fieldTears1, flickWidth, newId, defaultChart, fromJSON, toJSON, validate, stats, dedupeLanes, parseOsu, convertOsu, trimStart, wavBytes };
})(typeof window !== 'undefined' ? window : globalThis);
