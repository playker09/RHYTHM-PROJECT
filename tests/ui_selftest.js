// 실제 페이지 안에서 합성 마우스 이벤트로 에디터 조작을 검증한다 (launcher.py --dev, ?selftest=1).
(async function () {
  const P = window.PT, S = P.S, results = [];
  const ok = (name, cond, detail) => results.push({ name, ok: !!cond, detail: cond ? '' : String(detail === undefined ? '' : detail) });
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const cv = P.canvas;
  const ev = (type, x, y, o) => {
    const r = cv.getBoundingClientRect();
    const e = new MouseEvent(type, Object.assign({ clientX: r.left + x, clientY: r.top + y, button: 0, bubbles: true }, o || {}));
    (type === 'mousedown' ? cv : window).dispatchEvent(e);
  };
  const click = (x, y, o) => { ev('mousedown', x, y, o); ev('mouseup', x, y, o); };
  const last = () => S.chart.notes[S.chart.notes.length - 1];
  const key = (k, o) => window.dispatchEvent(new KeyboardEvent('keydown', Object.assign({ key: k, bubbles: true }, o || {})));

  try {
    for (let i = 0; i < 200 && !(S.song && S.chart.notes.length); i++) await sleep(50);
    await sleep(100);
    S.cur = 40000; await sleep(100); // 빈 구간으로 이동 + 레이아웃 갱신
    const n0 = S.chart.notes.length;
    ok('샘플 로드됨', n0 === 77, n0);
    // 가상 시간으로 돌아서 sleep 은 디코딩을 기다려 주지 않는다. 실제 요청을 주고받으며 기다린다
    for (let i = 0; i < 400 && !S.audioBuf; i++) await (await fetch('/api/chart?song=sample&t=' + encodeURIComponent(window.__TOKEN))).text();
    ok('재생은 디코딩한 WAV 로 한다 (중간부터 틀어도 위치가 정확하게)', S.audioBuf && P.audioEl.src.startsWith('blob:'), P.audioEl.src);

    { // 앞부분 자르기. 되돌려서 원래 노래와 채보로 끝낸다
      const real = window.confirm, buf = S.audioBuf, audio = S.chart.meta.audio, keep = JSON.stringify(P.Core.toJSON(S.chart)), songs = S.songs; let asked = 0;
      const loaded = async (old) => { for (let i = 0; i < 400 && !(S.audioBuf && S.audioBuf !== old); i++) await (await fetch('/api/chart?song=sample&t=' + encodeURIComponent(window.__TOKEN))).text(); };
      window.confirm = () => { asked++; return true; };
      S.cur = 10100; await P.trimLead();
      ok('앞부분 자르기: 다른 난이도에 노트가 있으면 하지 않는다', asked === 0 && S.chart.meta.audio === audio && S.audioBuf === buf);
      S.songs = songs.map((s) => ({ ...s, charts: { NM: s.charts.NM } }));
      const off = +S.chart.meta.offset || 0, want = P.Core.trimStart(S.chart, 10100), n = S.chart.notes.filter((x) => P.Core.noteStart(x) >= 10100).length;
      await P.trimLead(); await loaded(buf);
      const cut = Math.round((want.audioMs * buf.sampleRate) / 1000), a = buf.getChannelData(0), b = S.audioBuf.getChannelData(0);
      let worst = 0; for (let i = 1000; i < b.length; i += 997) worst = Math.max(worst, Math.abs(b[i] - Math.max(-1, Math.min(1, a[i + cut]))));
      ok('앞부분 자르기: 빨간 선에 있던 소리부터 시작한다', asked === 1 && want.audioMs === 10100 - off && b.length === a.length - cut && worst < 0.001, `${asked} ${want.audioMs} ${a.length - cut - b.length} ${worst}`);
      ok('앞부분 자르기: 남은 노트와 새 파일로 바뀐다', S.chart.notes.length === n && n > 0 && S.chart.meta.audio.endsWith('초 자름).wav') && S.audioFiles.includes(S.chart.meta.audio) && S.audioFiles.includes(audio) && S.cur === want.offset, S.chart.meta.audio);
      const cutBuf = S.audioBuf; P.undo(); await loaded(cutBuf);
      ok('앞부분 자르기: 되돌리면 노래도 원래대로', S.chart.meta.audio === audio && S.audioBuf.length === buf.length && JSON.stringify(P.Core.toJSON(S.chart)) === keep);
      window.confirm = real; S.songs = songs; S.cur = 40000; await sleep(100); }

    P.setTool('tap');
    click(P.laneCx(2), P.yOf(40010)); // 스냅되어 40000
    ok('탭 배치(스냅)', S.chart.notes.length === n0 + 1 && last().type === 'tap' && last().time === 40000 && last().lane === 2, JSON.stringify(last()));
    click(P.laneCx(2), P.yOf(40000));
    ok('같은 자리 탭 클릭 = 삭제', S.chart.notes.length === n0);
    click(P.laneCx(2), P.yOf(40000));
    P.undo(); ok('undo', S.chart.notes.length === n0);
    P.redo(); ok('redo', S.chart.notes.length === n0 + 1);

    P.setTool('hold');
    ev('mousedown', P.laneCx(1), P.yOf(41000)); ev('mousemove', P.laneCx(1), P.yOf(42000)); ev('mouseup', P.laneCx(1), P.yOf(42000));
    ok('홀드 드래그 생성', last().type === 'hold' && last().time === 41000 && last().end === 42000 && last().lane === 1, JSON.stringify(last()));
    click(P.laneCx(1), P.yOf(41500));
    ok('겹치는 홀드 시작은 거부', S.chart.notes.length === n0 + 2);

    P.setTool('flick');
    click(P.xAir(0.5), P.yOf(43000));
    ok('플릭 배치', last().type === 'flick' && last().x === 0.5 && last().dir === 'right' && last().time === 43000, JSON.stringify(last()));
    ok('플릭 폭: 새 플릭은 기본 폭', last().width === S.flickWidth && P.Core.flickWidth(last()) === S.flickWidth, JSON.stringify(last()));
    { const fw0 = last(); const w0 = fw0.width; P.setTool('select'); click(P.xAir(0.5), P.yOf(43000));
      P.canvas.dispatchEvent(new WheelEvent('wheel', { deltaY: -100, altKey: true, bubbles: true, cancelable: true }));
      ok('플릭 폭: Alt+휠로 선택한 플릭 폭 조절', Math.abs(fw0.width - Math.min(1, w0 + 0.05)) < 1e-9, JSON.stringify(fw0));
      P.undo(); ok('플릭 폭: 되돌리기', S.chart.notes.find((n) => n.type === 'flick' && n.time === 43000).width === w0); }
    { const f0 = () => S.chart.notes.find((n) => n.type === 'flick' && n.time === 43000); const hw0 = P.Core.flickWidth(f0()) / 2;
      ev('mousedown', P.xAir(0.5 + hw0), P.yOf(43000)); ev('mousemove', P.xAir(0.9), P.yOf(43000)); ev('mouseup', P.xAir(0.9), P.yOf(43000));
      ok('플릭 폭: 끝을 끌어서 조절', f0().width === 0.8 && f0().x === 0.5 && S.flickWidth === 0.8, JSON.stringify(f0()));
      ev('mousedown', P.xAir(0.5 - 0.4), P.yOf(43000)); ev('mousemove', P.xAir(0.35), P.yOf(43000)); ev('mouseup', P.xAir(0.35), P.yOf(43000));
      ok('플릭 폭: 왼쪽 끝도 조절', f0().width === 0.3 && f0().x === 0.5, JSON.stringify(f0()));
      P.undo(); P.undo(); ok('플릭 폭: 드래그 되돌리기', P.Core.flickWidth(f0()) === hw0 * 2, JSON.stringify(f0())); S.flickWidth = hw0 * 2; }

    P.setTool('field'); S.defWidth = 0.3;
    click(P.xAir(0.3), P.yOf(44000)); click(P.xAir(0.7), P.yOf(46000));
    ok('필드 초안(확정 전)', !!S.draft && S.draft.keys.length === 2 && S.chart.notes.length === n0 + 3);
    key('Enter');
    const f = last();
    ok('필드 Enter 확정', f.type === 'field' && f.keys.length === 2 && f.keys[0].center === 0.3 && f.keys[1].time === 46000, JSON.stringify(f));
    click(P.xAir(0.5), P.yOf(45000)); click(P.xAir(0.5), P.yOf(47000)); key('Enter');
    ok('겹치는 필드 확정 거부', S.chart.notes.length === n0 + 4 && !!S.draft);
    key('Escape'); ok('Esc 초안 취소', !S.draft);
    { const u = S.undo.length, n = S.chart.notes.length, cur = S.cur; click(P.xAir(0.5), P.yOf(48000)); click(P.xAir(0.6), P.yOf(49000)); click(P.xAir(0.7), P.yOf(50000)); key('z', { ctrlKey: true });
      ok('찍는 중 Ctrl+Z 는 마지막 키프레임만', S.draft && S.draft.keys.length === 2 && S.undo.length === u && S.chart.notes.length === n);
      P.startTest(); const made = S.chart.notes.find((x) => x.type === 'field' && x.keys[0].time === 48000); ok('찍다가 테스트하면 필드가 확정된다', !S.draft && !!S.test && made && made.keys.length === 2);
      P.closeTest(); S.cur = cur; P.mutate(() => { S.chart.notes = S.chart.notes.filter((x) => x !== made); }); S.sel.clear(); await sleep(150); ok('확정은 한 번의 편집', S.chart.notes.length === n && S.undo.length === u + 2); }

    { const tap = S.chart.notes.find((n) => n.type === 'tap' && n.time === 40000 && n.lane === 2);
      const c0 = S.chart.notes.length;
      S.sel = new Set([tap.id]); key('c', { ctrlKey: true }); S.cur = 40000; key('v', { ctrlKey: true });
      ok('제자리 붙여넣기 = 중복 노트 안 생김', S.chart.notes.length === c0 &&
        S.chart.notes.filter((n) => n.type === 'tap' && n.time === 40000 && n.lane === 2).length === 1, S.chart.notes.length - c0);
      ok('중복 정리 후 겹침 오류 없음', !S.issues.some((i) => i.level === 'error' && i.msg.includes('겹칩니다')));
      S.sel.clear(); S.cur = 40000; }

    { // 스냅 밖(어긋난) 노트를 복붙한 뒤 그 자리에 탭 도구로 찍으면: 새로 찍히지 않고 그 노트가 지워진다 (몇 ms 차이 중복 방지)
      P.mutate(() => { S.chart.notes.push({ id: P.Core.newId(), type: 'tap', time: 49493, lane: 1 }); });
      const c0 = S.chart.notes.length;
      P.setTool('tap'); click(P.laneCx(1), P.yOf(49500));
      ok('몇 ms 옆에 탭 = 그 노트 지움 (중복 안 생김)', S.chart.notes.length === c0 - 1 && !S.chart.notes.some((n) => n.lane === 1 && Math.abs(n.time - 49500) < 20), S.chart.notes.length - c0);
    } // undo 는 쓰지 않는다: 채보 객체가 통째로 바뀌어 아래 검사가 들고 있는 필드 참조가 끊긴다

    P.setTool('select');
    const h1 = P.hit(P.xAir(0.3), P.yOf(44000));
    ok('필드 키프레임 히트', h1 && h1.part === 'key' && h1.idx === 0, JSON.stringify(h1 && h1.part));
    ev('mousedown', P.xAir(0.3), P.yOf(44000)); ev('mousemove', P.xAir(0.5), P.yOf(44250)); ev('mouseup', P.xAir(0.5), P.yOf(44250));
    ok('키프레임 드래그(시간·중심)', f.keys[0].center === 0.5 && f.keys[0].time === 44250, JSON.stringify(f.keys[0]));
    ev('mousedown', P.xAir(0.5 + 0.15), P.yOf(44250)); ev('mousemove', P.xAir(0.5 + 0.25), P.yOf(44250)); ev('mouseup', 0, 0);
    ok('키프레임 가장자리 드래그 = 폭', Math.abs(f.keys[0].width - 0.5) < 1e-9, f.keys[0].width);

    const tap = S.chart.notes.find((n) => n.type === 'tap' && n.time === 40000 && n.lane === 2);
    ev('mousedown', P.laneCx(2), P.yOf(40000)); ev('mousemove', P.laneCx(3), P.yOf(40250)); ev('mouseup', P.laneCx(3), P.yOf(40250));
    ok('선택 후 이동(레인+시간)', tap.lane === 3 && tap.time === 40250 && S.sel.has(tap.id), JSON.stringify(tap));
    key('m'); ok('M 좌우 반전', tap.lane === 0, tap.lane);

    // 박스 선택 → 복사/붙여넣기
    S.cur = 43000; await sleep(60);
    ev('mousedown', P.xAir(0.2), P.yOf(43500)); ev('mousemove', P.xAir(0.9), P.yOf(42500)); ev('mouseup', P.xAir(0.9), P.yOf(42500));
    const fl = S.chart.notes.find((n) => n.type === 'flick' && n.time === 43000);
    ok('박스 선택', S.sel.size === 1 && S.sel.has(fl.id), [...S.sel]);
    S.cur = 48000; key('c', { ctrlKey: true }); key('v', { ctrlKey: true });
    ok('복사/붙여넣기', last().type === 'flick' && last().time === 48000, JSON.stringify(last()));
    P.deleteSelected();
    ok('삭제', !S.chart.notes.some((n) => n.type === 'flick' && n.time === 48000));

    const errs = P.validate().filter((i) => i.level === 'error');
    ok('편집 후 검증 오류 없음', errs.length === 0, JSON.stringify(errs));

    // 저장 → 서버 로더 검증
    await P.save(); await sleep(300);
    const r = await (await fetch('/api/chart?song=sample&t=' + encodeURIComponent(window.__TOKEN))).json();
    ok('저장 후 파일 노트 수 일치', r.chart && r.chart.notes.length === S.chart.notes.length && S.dirty === false, r.chart && r.chart.notes.length + ' vs ' + S.chart.notes.length);
    const times = r.chart.notes.map((n) => (n.type === 'field' ? n.keys[0].time : n.time));
    ok('저장 파일 노트 시간순 + 정수 ms', times.every((t, i) => i === 0 || times[i - 1] <= t) && times.every(Number.isInteger));

    // 오디오 파일 추가 (파일 선택창을 흉내: input.click 을 가로채 파일을 주입)
    const realClick = HTMLInputElement.prototype.click;
    HTMLInputElement.prototype.click = function () {
      if (this.type !== 'file') return realClick.call(this);
      const dt = new DataTransfer();
      dt.items.add(new File([new Uint8Array(64)], 'extra.ogg', { type: 'audio/ogg' }));
      this.files = dt.files;
      setTimeout(() => this.dispatchEvent(new Event('change')), 0);
    };
    P.addAudio(); await sleep(800);
    HTMLInputElement.prototype.click = realClick;
    ok('오디오 추가: meta.audio 갱신 + 목록 반영', S.chart.meta.audio === 'extra.ogg' && S.audioFiles.includes('extra.ogg'), S.chart.meta.audio);
    ok('오디오 추가: 임시 input 정리', !document.querySelector('input[type=file][style*="none"]'));

    // --- 박자 맞추기 / 스냅 / 키보드로 찍기 (저장된 파일에는 영향 없음)
    P.setTool('select'); S.sel.clear(); S.snap = 16;
    S.cur = 46000; await sleep(60);
    ok('마디·박 표시', P.beatLabel(46000) === '24마디 1박' && P.beatLabel(46250) === '24마디 1박 +2/4', P.beatLabel(46000) + ' / ' + P.beatLabel(46250));
    const nb = S.chart.notes.length;
    key('a', { code: 'KeyA' });
    ok('멈춘 상태 A = 빨간 선에 탭', S.chart.notes.length === nb + 1 && last().lane === 0 && last().time === 46000, JSON.stringify(last()));
    key('a', { code: 'KeyA' });
    ok('같은 자리 A 한 번 더 = 삭제', S.chart.notes.length === nb);
    P.setTool('tap');
    ev('mousedown', P.laneCx(3), P.yOf(46000)); ev('mousemove', P.laneCx(3), P.yOf(46500)); ev('mouseup', P.laneCx(3), P.yOf(46500));
    ok('탭 도구로 끌면 홀드', last().type === 'hold' && last().time === 46000 && last().end === 46500, JSON.stringify(last()));
    P.setTool('select');
    P.mutate(() => { S.chart.notes.push({ id: 8888, type: 'tap', time: 47013, lane: 1 }); });
    S.sel = new Set([8888]); P.quantizeSelected();
    ok('Q = 격자에 맞추기', S.chart.notes.find((n) => n.id === 8888).time === 47000, S.chart.notes.find((n) => n.id === 8888).time);
    S.snap = 0; ok('스냅 끔 = 1ms 단위', P.snapT(47013.4) === 47013, P.snapT(47013.4)); S.snap = 16;
    const off0 = +S.chart.meta.offset || 0;
    S.cur = 46100; P.setDownbeatHere();
    ok('빨간 선을 마디 첫 박으로', (+S.chart.meta.offset || 0) !== off0 && P.beatLabel(S.cur).endsWith('마디 1박'), S.chart.meta.offset + ' / ' + P.beatLabel(S.cur));
    P.undo();
    ok('첫 박 맞추기 되돌리기', (+S.chart.meta.offset || 0) === off0, S.chart.meta.offset);
    P.setBpmHere(150);
    ok('BPM 바꾸기', S.chart.timing[0].bpm === 150, S.chart.timing[0].bpm);
    P.undo();
    S.sel.clear(); S.cur = 40000; await sleep(60);

    // --- 연출 효과 트랙
    const fxX = (i) => P.L.fxX + (i + 0.5) * P.fxSubW();
    click(fxX(0), P.yOf(40000));
    const e0 = S.chart.effects[0];
    ok('연출 트랙 클릭 = 발광 추가', S.chart.effects.length === 1 && e0.type === 'flash' && e0.time === 40000 && e0.duration === 0 && e0.side === 'left', JSON.stringify(S.chart.effects));
    ok('추가한 연출이 선택됨', S.fxSel === e0.id);
    ev('mousedown', fxX(2), P.yOf(40500)); ev('mousemove', fxX(2), P.yOf(41000)); ev('mouseup', fxX(2), P.yOf(41000));
    const e1 = S.chart.effects[1];
    ok('끌어서 길이 있는 글리치', e1 && e1.type === 'glitch' && e1.time === 40500 && e1.duration === 500, JSON.stringify(e1));
    ev('mousedown', fxX(2), P.yOf(40500)); ev('mousemove', fxX(2), P.yOf(40750)); ev('mouseup', fxX(2), P.yOf(40750));
    ok('연출 끌어서 이동', e1.time === 40750 && S.chart.effects.length === 2, e1.time);
    P.undo(); ok('연출 이동 되돌리기', S.chart.effects[1].time === 40500);
    const js = P.Core.toJSON(S.chart);
    ok('저장 형식: effects 배열(id 없음)', Array.isArray(js.effects) && js.effects.length === 2 && js.effects[0].id === undefined && js.effects[1].duration === 500, JSON.stringify(js.effects));
    ok('다시 읽어도 유지', P.Core.fromJSON(js).effects.length === 2);
    await P.save(); await sleep(200);
    const savedFx = (await (await fetch('/api/chart?song=sample&diff=NM&t=' + encodeURIComponent(window.__TOKEN))).json()).chart.effects;
    ok('서버 저장 후 파일에 effects 남음', Array.isArray(savedFx) && savedFx.length === 2, JSON.stringify(savedFx));
    ev('mousedown', fxX(0), P.yOf(40000), { button: 2 });
    ok('우클릭 = 연출 삭제', S.chart.effects.length === 1 && S.chart.effects[0].type === 'glitch', JSON.stringify(S.chart.effects));
    click(fxX(1), P.yOf(40500)); ok('글리치 1 과 2 를 같은 자리에 겹쳐 놓기', S.chart.effects.length === 2 && S.chart.effects[1].type === 'glitch1' && S.chart.effects[1].time === 40500, JSON.stringify(S.chart.effects));
    P.undo();
    // 테스트 화면에 연출이 그려진다: 같은 순간을 연출이 있을 때와 없을 때 그려서 견준다
    { const cv = document.createElement('canvas'); cv.style.cssText = 'position:fixed;left:0;top:0;width:480px;height:480px'; document.body.append(cv);
      const view = new PlayTest.PlayView(cv), j = new PlayTest.PlayJudge(S.chart, S.timing, 0, { graceMs: 150, auto: true, onJudge() {} }); j.combo = 123;
      const shot = (effects, result) => { view.draw(j, S.timing, 1010, { hispeed: 1, clock: 1000, effects, result }); return cv.getContext('2d').getImageData(0, 0, cv.width, cv.height).data; };
      const diff = (a, b) => { let n = 0; for (let i = 0; i < a.length; i += 4) if (Math.abs(a[i] - b[i]) + Math.abs(a[i + 1] - b[i + 1]) + Math.abs(a[i + 2] - b[i + 2]) > 24) n++; return n / (a.length / 4); };
      const base = shot([]);
      for (const f of [{ type: 'flash', side: 'left', strength: 1, duration: 100 }, { type: 'glitch1', strength: 1, duration: 500 }, { type: 'glitch', strength: 1, duration: 500 }, { type: 'spin', turns: 1, dir: 'cw', duration: 40 }]) {
        const d = diff(base, shot([{ time: 1000, ...f }])); ok('테스트 화면에 연출이 보인다: ' + f.type, d > 0.01, d); }
      ok('연출이 끝나면 원래 화면', diff(base, shot([{ type: 'glitch', time: 0, duration: 500, strength: 1 }, { type: 'spin', time: 0, duration: 900, turns: 1, dir: 'cw' }])) === 0);
      cv.remove(); }

    // --- .osu 불러오기: 바닥만 바뀌고 공중 노트/연출/박자선은 그대로
    const osuTxt = ['osu file format v14', '[General]', 'Mode: 3', '[Difficulty]', 'CircleSize:4', '[TimingPoints]', '0,500,4,2,1,60,1,0', '[HitObjects]',
      '64,192,1000,1,0,0:0:0:0:', '448,192,2000,128,0,3000:0:0:0:0:'].join('\n');
    const isAir = (n) => n.type === 'field' || n.type === 'flick';
    const airBefore = JSON.stringify(S.chart.notes.filter(isAir)), fxBefore = JSON.stringify(S.chart.effects), allBefore = S.chart.notes.length, offBefore = +S.chart.meta.offset || 0;
    P.openOsu(osuTxt, 'a.osu');
    ok('.osu 창: 공중 노트가 있으면 박자선 유지가 기본', document.querySelector('#dlgOsu').open && !document.querySelector('#osuTiming').checked && document.querySelector('#osuInfo').textContent.includes('홀드 1개'), document.querySelector('#osuInfo').textContent);
    document.querySelector('#osuGo').click(); await sleep(60);
    const floorNow = S.chart.notes.filter((n) => !isAir(n));
    ok('.osu 불러오기: 바닥만 교체', !document.querySelector('#dlgOsu').open && floorNow.length === 2 && floorNow[0].lane === 0 && floorNow[1].type === 'hold' && floorNow[1].lane === 3 && floorNow[1].end - floorNow[1].time === 1000, JSON.stringify(floorNow));
    ok('.osu 불러오기: 공중 노트와 연출은 그대로', JSON.stringify(S.chart.notes.filter(isAir)) === airBefore && airBefore !== '[]' && JSON.stringify(S.chart.effects) === fxBefore && (+S.chart.meta.offset || 0) === offBefore);
    P.undo();
    ok('.osu 불러오기 한 번에 되돌리기', S.chart.notes.length === allBefore, S.chart.notes.length);
    P.openOsu('not osu', 'b.osu');
    ok('엉뚱한 파일은 창을 안 연다', !document.querySelector('#dlgOsu').open);

    // 지직 필드: 여러 필드를 하나로 합치고, 같은 구간에 글리치를 넣는다
    { const keep = JSON.stringify(S.chart.notes.length), fx0 = S.chart.effects.length;
      P.mutate(() => { for (const [id, a] of [[9001, 70000], [9002, 70600]]) S.chart.notes.push({ id, type: 'field', keys: [{ time: a, center: 0.5, width: 0.1 }, { time: a + 500, center: 0.5, width: 0.5 }] }); S.sel = new Set([9001, 9002]); });
      P.mergeNoisy(); const m = last();
      ok('지직: 필드 합치기', S.chart.notes.length === +keep + 1 && m.noise === 0.7 && m.keys.length === 2 && m.keys[0].time === 70000 && m.keys[1].time === 71100 && Math.abs(m.keys[0].width - 0.3) < 1e-9, JSON.stringify(m));
      P.glitchOver(m, 'glitch'); P.glitchOver(m, 'glitch'); const g = S.chart.effects[S.chart.effects.length - 1];
      ok('지직: 같은 구간에 글리치 한 번만', S.chart.effects.length === fx0 + 1 && g.type === 'glitch' && g.time === 70000 && g.duration === 1100, JSON.stringify(g));
      P.undo(); P.undo(); P.undo();
      ok('지직: 되돌리기', S.chart.notes.length === +keep && S.chart.effects.length === fx0, S.chart.notes.length); }

    // --- 구간 반복
    P.setTool('select'); S.sel.clear(); S.cur = 44000; await sleep(60);
    const gx = 60;
    ev('mousedown', gx, P.yOf(44100)); ev('mousemove', gx, P.yOf(46900)); ev('mouseup', gx, P.yOf(46900));
    ok('반복: 왼쪽 눈금을 끌면 마디 단위 구간', S.loop && S.loop.a === 44000 && S.loop.b === 48000 && !S.test, JSON.stringify(S.loop));
    ev('mousedown', gx, P.yOf(48000)); ev('mousemove', gx, P.yOf(45900)); ev('mouseup', gx, P.yOf(45900));
    ok('반복: 끝 선을 끌어 고치기', S.loop && S.loop.a === 44000 && S.loop.b === 46000 && !S.test, JSON.stringify(S.loop));
    key('l'); ok('반복: L 로 끄기', !S.loop);
    { const id = S.chart.notes.find((n) => n.type === 'field').id, f0 = S.chart.notes.find((n) => n.id === id);
      S.sel = new Set([id]); key('l');
      ok('반복: 고른 노트가 든 마디', S.loop && S.loop.a <= f0.keys[0].time && S.loop.b > f0.keys[f0.keys.length - 1].time && S.loop.a % 2000 === 0 && S.loop.b % 2000 === 0, JSON.stringify([S.loop, f0.keys]));
      P.clearLoop(); S.sel.clear(); }
    P.setLoop(44000, 45999, true); S.cur = 20000; P.play();
    ok('반복: 구간 밖에서 재생하면 구간 처음부터', S.cur === 44000, S.cur);
    P.stop(); P.clearLoop();
    ev('mousedown', gx, P.yOf(44000)); ev('mouseup', gx, P.yOf(44000));
    ok('눈금을 그냥 누르면 전처럼 테스트', S.test && S.test.from === 44000 && !S.test.looping, S.test && S.test.from);
    P.closeTest(); await sleep(60);

    // --- 손 부담 그래프
    { const w = P.handLoad(); ok('부담 그래프: 채보가 그대로면 다시 재지 않는다', w === P.handLoad());
      P.mutate(() => { for (let i = 0; i < 6; i++) S.chart.notes.push({ id: P.Core.newId(), type: 'tap', time: 80000 + i * 150, lane: i % 4 }); });
      ok('부담 그래프: 고치면 다시 잰다', P.handLoad() !== w && P.handLoad().left[80000 / w.step + 2] >= 5, P.handLoad().left[80000 / w.step + 2]);
      P.undo(); S.cur = 0; await sleep(60);
      ev('mousedown', P.L.mapX + 10, P.mapY(30000)); ev('mouseup', P.L.mapX + 10, P.mapY(30000));
      ok('부담 그래프: 누르면 그 위치로', P.L.mapW > 0 && Math.abs(S.cur - 30000) < 200, S.cur); }

    // --- 자동 보관: 저장하지 않고 닫은 작업을 다시 열 때 되살린다
    { const real = window.confirm; window.confirm = () => true;
      await P.save(); await sleep(60);
      const saved = S.chart.notes.length;
      ok('보관: 저장한 뒤에는 바뀐 것이 없다', S.dirty === false, S.dirty);
      P.mutate(() => { S.chart.notes.push({ id: P.Core.newId(), type: 'tap', time: 90000, lane: 1 }); });
      await P.keepNow();
      ok('보관: 바뀐 것을 보관', S.seq === S.keptSeq && document.querySelector('#keepInfo').textContent.startsWith('자동 보관 '), document.querySelector('#keepInfo').textContent);
      S.dirty = false; await P.openSong('sample', 'NM'); await sleep(60); // 저장하지 않고 꺼진 뒤 다시 연 것처럼
      const dlg = document.querySelector('#dlgKeep');
      ok('보관: 다시 열면 되살릴지 묻는다', dlg.open && S.chart.notes.length === saved && document.querySelector('#keepMsg').textContent.includes(`노트 ${saved + 1}개`), document.querySelector('#keepMsg').textContent);
      document.querySelector('#keepGo').click(); for (let i = 0; i < 40 && S.chart.notes.length === saved; i++) await sleep(50);
      ok('보관: 되살리기', !dlg.open && S.chart.notes.length === saved + 1 && S.dirty, S.chart.notes.length - saved);
      P.undo(); ok('보관: 되살린 것도 Ctrl+Z', S.chart.notes.length === saved);
      P.redo(); await P.openSong('sample', 'NM'); await sleep(60);
      ok('보관: 버리고 다시 열면 묻지 않는다', !dlg.open && S.chart.notes.length === saved);
      await P.openKeeps();
      ok('보관: 버린 것도 목록에는 있다', dlg.open && document.querySelectorAll('#keepList button').length >= 1, document.querySelector('#keepMsg').textContent);
      document.querySelector('#keepClose').click(); window.confirm = real; }

    { // 마구 조작하기(2026-12-25)에서 나온 것들. 원래 채보로 되돌려 놓고 끝낸다
      const keep = JSON.stringify(S.chart), bpm0 = S.timing.bpmAt(0); S.snap = 16; S.sel.clear();
      P.mutate(() => { S.chart.notes = [{ id: 9101, type: 'tap', time: 30, lane: 0 }, { id: 9102, type: 'tap', time: 2000, lane: 1 }, { id: 9103, type: 'field', keys: [{ time: 4000, center: 0.5, width: 0.3 }, { time: 4030, center: 0.6, width: 0.3 }] }]; });
      const nt = (id) => S.chart.notes.find((n) => n.id === id);
      S.sel = new Set([9101]); key('ArrowDown', { shiftKey: true });
      ok('곡 시작보다 앞으로는 안 옮긴다', nt(9101).time === 30, nt(9101).time);
      P.setBpmHere(195.5); S.sel = new Set([9103]); key('q');
      ok('격자에 맞춰도 필드 키프레임이 같은 시각으로 붙지 않는다', nt(9103).keys[1].time - nt(9103).keys[0].time > 0.5, JSON.stringify(nt(9103).keys));
      S.sel.clear(); P.setTool('select'); S.cur = 1500; await sleep(60);
      ev('mousedown', P.laneCx(1), P.yOf(2000)); ev('mousemove', P.laneCx(1), P.yOf(2500)); const moved = nt(9102).time, u = S.undo.length;
      key('z', { ctrlKey: true }); ev('mousemove', P.laneCx(1), P.yOf(2900)); ev('mouseup', P.laneCx(1), P.yOf(2900));
      ok('끄는 도중에 되돌리면 거기서 끝난다', moved > 2100 && nt(9102).time === 2000 && S.undo.length === u - 1, `${moved} ${nt(9102).time} ${S.undo.length - u}`);
      S.sel = new Set([9102]); ev('mousedown', P.laneCx(1), P.yOf(2000), { shiftKey: true });
      ok('Shift+클릭으로 선택에서 빼면 끌리지 않는다', !S.sel.has(9102) && !S.drag); ev('mouseup', P.laneCx(1), P.yOf(2000));
      P.mutate(() => { S.chart = JSON.parse(keep); }); S.sel.clear(); ok('원래대로', S.timing.bpmAt(0) === bpm0);
      const au = S.chart.meta.audio, warned = () => S.issues.some((i) => i.msg.includes('곡 목록에 나오지 않습니다')); P.mutate(() => { S.chart.meta.audio = 'none.wav'; });
      const w1 = warned(); P.mutate(() => { S.chart.meta.audio = au; }); ok('없는 오디오를 알려 준다', w1 && !warned(), S.audioFiles + ' ' + au); }

    { // 이어 붙이기 / 잘라내기. 원래 채보로 되돌려 놓고 끝낸다
      const keep = JSON.stringify(S.chart), b = 500, at = (l) => S.chart.notes.map((n) => `${n.type[0]}${(n.type === 'field' ? n.keys[0].time : n.time) / b}`).join(' ') === l || S.chart.notes.map((n) => n.time).join(' ');
      const set = (notes) => { P.mutate(() => { S.chart.timing = [{ time: 0, bpm: 120 }]; S.chart.effects = []; S.chart.notes = notes.map((n, i) => ({ id: 9200 + i, lane: i % 4, type: 'tap', ...n })); }); S.sel = new Set(S.chart.notes.map((n) => n.id)); S.cur = 0; };
      set([{ time: 4 * b }, { time: 4.5 * b }]); key('d', { ctrlKey: true }); const one = at('t4 t4.5 t5 t5.5'); key('d', { ctrlKey: true });
      ok('Ctrl+D: 한 박 안의 노트는 다음 박에, 또 누르면 그 다음 박에', one === true && at('t4 t4.5 t5 t5.5 t6 t6.5') === true && S.sel.size === 2, one + ' ' + at('t4 t4.5 t5 t5.5 t6 t6.5'));
      set([{ time: 4 * b }, { time: 7 * b }]); key('d', { ctrlKey: true }); ok('Ctrl+D: 네 박짜리는 한 마디 뒤에', at('t4 t7 t8 t11') === true, at('t4 t7 t8 t11'));
      set([{ type: 'hold', time: 0, end: 4 * b }, { type: 'field', keys: [{ time: 0, center: 0.5, width: 0.3 }, { time: 4 * b, center: 0.6, width: 0.3 }] }]); delete S.chart.notes[1].lane; key('d', { ctrlKey: true });
      ok('Ctrl+D: 딱 한 마디짜리 홀드는 바로 이어진다', S.chart.notes.length === 4 && S.chart.notes.some((n) => n.type === 'hold' && n.time === 4 * b && n.end === 8 * b), S.chart.notes.length);
      set([{ time: 4 * b }, { time: 5 * b }]); key('x', { ctrlKey: true }); const gone = S.chart.notes.length === 0; S.cur = -900; key('v', { ctrlKey: true });
      ok('Ctrl+X: 잘라내서 옮기기 (곡 시작보다 앞에는 안 붙는다)', gone && at('t0 t1') === true, at('t0 t1'));
      P.mutate(() => { S.chart = JSON.parse(keep); }); S.sel.clear(); }

    { // 프로그램을 껐다 켜서 예전 창의 요청을 받아 주지 않을 때(403): 저장하면 파일로 내려받는다
      const real = window.fetch, click = HTMLAnchorElement.prototype.click; let got = '';
      window.fetch = () => Promise.resolve(new Response('{"ok":false,"error":"forbidden"}', { status: 403 })); HTMLAnchorElement.prototype.click = function () { got = this.download; };
      const d0 = S.dirty; S.dirty = true; await P.save(); window.fetch = real; HTMLAnchorElement.prototype.click = click;
      ok('예전 창에서 저장하면 파일로 남긴다', got === `${S.diff.toLowerCase()}.json` && S.dirty && !document.querySelector('#toast').textContent.includes('forbidden'), got); S.dirty = d0; }

    { // 곡 · BPM 탭: 지금 빨간 선이 있는 구간의 BPM 을 다룬다
      const keep = JSON.stringify(S.chart), until = async (fn) => { for (let i = 0; i < 100 && !fn(); i++) await sleep(20); }, tab = () => document.querySelector('#tab-song .row.tight');
      document.querySelector('#tabs button[data-tab=song]').click();
      PT.mutate(() => { S.chart.timing = [{ time: 0, bpm: 120 }, { time: 8000, bpm: 60 }]; S.chart.notes = [{ id: 990001, type: 'tap', lane: 0, time: 1000 }]; });
      const shown = () => tab().querySelector('input').value;
      PT.setCur(12000); await until(() => shown() === '60');
      ok('빨간 선을 다른 BPM 구간으로 옮기면 BPM 칸도 따라온다', tab().querySelector('input').value === '60', tab().querySelector('input').value);
      const inp = tab().querySelector('input'), x2 = [...tab().querySelectorAll('button')].find((b) => b.textContent === '×2');
      inp.focus(); inp.value = '50'; x2.dispatchEvent(new MouseEvent('mousedown', { bubbles: true }));
      inp.dispatchEvent(new Event('change')); inp.blur(); await sleep(80);
      const alive = x2.isConnected; x2.dispatchEvent(new MouseEvent('mouseup', { bubbles: true })); if (alive) x2.click(); await until(() => shown() === '100');
      ok('BPM 을 넣고 바로 ×2 를 눌러도 넣은 값의 두 배가 된다', alive && S.chart.timing[1].bpm === 100 && tab().querySelector('input').value === '100', `${alive} ${S.chart.timing[1].bpm}`);
      const undo0 = S.undo.length, dirty0 = S.dirty, snap0 = S.snap; S.snap = 16; S.dirty = false; S.sel = new Set([990001]); key('q');
      ok('이미 격자에 맞은 노트에 Q 를 눌러도 되돌리기 칸과 저장 표시가 생기지 않는다', S.undo.length === undo0 && !S.dirty && S.chart.notes[0].time === 1000); S.snap = snap0; S.dirty = dirty0;
      S.sel = new Set([990001]); const snap = S.snap; S.snap = 16; key('ArrowUp', { shiftKey: true }); S.snap = snap;
      ok('노트를 한 칸 옮길 때는 노트가 있는 구간의 BPM 을 쓴다', S.chart.notes[0].time === 1125, S.chart.notes[0].time);
      PT.mutate(() => { const o = JSON.parse(keep); S.chart.timing = o.timing; S.chart.notes = o.notes; }); S.sel.clear(); PT.setCur(0); await sleep(80); }

    { // 파일 끌어다 놓기
      const osu = 'osu file format v14\n[General]\nMode: 3\n[Difficulty]\nCircleSize:4\n[TimingPoints]\n0,500,4,2,1,60,1,0\n[HitObjects]\n64,192,1000,1,0\n', dlg = document.querySelector('#dlgOsu'), info = () => document.querySelector('#osuInfo').textContent, opened = async () => { for (let i = 0; i < 80 && !dlg.open; i++) await sleep(50); };
      const drop = (names) => { const dt = new DataTransfer(); names.forEach((n) => dt.items.add(new File([osu], n))); const e = new DragEvent('drop', { dataTransfer: dt, bubbles: true, cancelable: true }); document.body.dispatchEvent(e); return e.defaultPrevented; };
      const all = drop(['a EZ.osu', 'a NM.osu', 'a HD.osu']); await opened(); const mine = dlg.open && info().includes(`a ${S.diff}.osu`); dlg.close();
      const other = S.diff === 'HD' ? 'EZ' : 'HD'; drop([`a [${other}].osu`]); await opened(); const warn = document.querySelector('#osuNote').textContent.includes(other); dlg.close();
      ok('.osu 를 끌어다 놓으면 지금 난이도 것을 불러오고, 이름의 난이도가 다르면 알린다', all && mine && warn, `${all} ${mine} ${warn}`);
      const nw = document.querySelector('#dlgNew'); drop(['Don\'t: Stop?.mp3']); await sleep(50);
      ok('노래를 놓으면 새 곡 창이 채워진다', nw.open && document.querySelector('#newFolder').value === "Don't Stop" && document.querySelector('#newAudio').files.length === 1, document.querySelector('#newFolder').value); nw.close();
      ok('다른 파일을 놓아도 화면이 바뀌지 않는다', drop(['x.png']) && !nw.open && !dlg.open); }

    { // 다른 프로그램이 같은 채보 파일을 고쳤을 때. 끝나면 파일과 화면을 원래대로
      const real = window.confirm, url = '/api/chart?song=sample&diff=' + S.diff + '&t=' + encodeURIComponent(window.__TOKEN);
      const read = async () => (await (await fetch(url)).json()).chart, orig = await read(), keep = JSON.stringify(S.chart);
      await fetch(url, { method: 'POST', body: JSON.stringify({ ...orig, notes: orig.notes.slice(1) }) }); let asked = 0;
      P.mutate(() => { S.chart.notes.push({ id: 9301, type: 'tap', time: 90000, lane: 0 }); });
      window.confirm = () => { asked++; return false; }; await P.save(); const kept = (await read()).notes.length;
      ok('밖에서 바뀐 파일: 물어보고, 취소하면 그대로 둔다', asked === 1 && kept === orig.notes.length - 1 && S.dirty, `${asked} ${kept}`);
      window.confirm = () => { asked++; return true; }; await P.save(); const over = (await read()).notes.some((n) => n.time === 90000); P.mutate(() => {}); await P.save();
      ok('확인하면 덮어쓰고, 그 뒤로는 다시 묻지 않는다', asked === 2 && over && !S.dirty, `${asked} ${over}`);
      window.confirm = real; P.mutate(() => { S.chart = JSON.parse(keep); }); await fetch(url, { method: 'POST', body: JSON.stringify(orig) }); S.rev = ''; }

    // 오류가 있으면 저장 거부
    P.mutate(() => { S.chart.notes.push({ id: 9999, type: 'tap', time: 1, lane: 7 }); });
    const before = JSON.stringify((await (await fetch('/api/chart?song=sample&t=' + encodeURIComponent(window.__TOKEN))).json()).chart);
    await P.save(); await sleep(200);
    const after = JSON.stringify((await (await fetch('/api/chart?song=sample&t=' + encodeURIComponent(window.__TOKEN))).json()).chart);
    ok('오류 있는 채보는 저장 안 됨', before === after);
  } catch (e) {
    ok('셀프테스트 예외 없음', false, e && e.stack);
  }
  document.title = results.every((x) => x.ok) ? 'PASS' : 'FAIL';
  const pre = document.createElement('pre'); pre.id = 'uiresults'; pre.textContent = JSON.stringify(results); document.body.append(pre);
})();
