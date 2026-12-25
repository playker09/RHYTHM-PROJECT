"""코어(JS) + 서버(Python) 테스트 실행기.
사용: python tests/run_tests.py [게임폴더]
- JS: 헤드리스 Chrome/Edge 로 core_tests.js 실행
- 서버: 임시 게임 폴더를 만들어 API (목록/저장/로더 검증/경로 차단/Range) 확인
"""
import html
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
TOOL = HERE.parent
sys.path.insert(0, str(TOOL))
import launcher  # noqa: E402

GAME = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(r"C:\Users\ADMIN\Downloads\RHYTHM-PROJECT")
fails = 0


def check(name, ok, detail=""):
    global fails
    print(("PASS " if ok else "FAIL ") + name + (f"  -> {detail}" if detail and not ok else ""))
    if not ok:
        fails += 1


# ---------------------------------------------------------------- JS 코어
def run_js():
    sample = json.loads((GAME / "charts" / "sample" / "nm.json").read_text(encoding="utf-8"))
    tmp = Path(tempfile.mkdtemp(prefix="pt_core_"))
    page = tmp / "t.html"
    page.write_text(
        "<!doctype html><meta charset=utf-8><body>"
        f"<script>window.__SAMPLE={json.dumps(sample)}</script>"
        f"<script src='{(TOOL / 'web' / 'core.js').as_uri()}'></script>"
        f"<script src='{(TOOL / 'web' / 'playtest.js').as_uri()}'></script>"
        f"<script src='{(TOOL / 'web' / 'autochart.js').as_uri()}'></script>"
        f"<script src='{(HERE / 'core_tests.js').as_uri()}'></script>",
        encoding="utf-8",
    )
    browser = launcher.find_browser()
    out = subprocess.run(
        [browser, "--headless=new", "--disable-gpu", "--allow-file-access-from-files", f"--user-data-dir={tmp / 'prof'}",
         "--virtual-time-budget=3000", "--dump-dom", page.as_uri()],
        capture_output=True, text=True, timeout=90, encoding="utf-8",
    ).stdout
    shutil.rmtree(tmp, ignore_errors=True)
    i = out.find('<pre id="results">')
    if i < 0:
        return check("JS 코어 테스트 실행", False, out[-400:])
    body = out[i + len('<pre id="results">'): out.find("</pre>", i)]
    for r in json.loads(html.unescape(body)):
        check("[js] " + r["name"], r["ok"], r["detail"])


# ---------------------------------------------------------------- 창이 닫혔는지 판단
def run_watch():
    def play(seconds, alive=True, ping_every=2.0, bye=None, reopen=None, stop_ping=None):
        """seconds 동안 돌리고 꺼진 시각(없으면 None)을 돌려준다."""
        w, pings, bye_at = launcher.Watch(), 0, None
        for i in range(int(seconds / w.STEP)):
            t = i * w.STEP
            on = (bye is None or t < bye or (reopen is not None and t >= reopen)) and (stop_ping is None or t < stop_ping)
            if ping_every and on and t % ping_every == 0:
                pings += 1
            if bye is not None and t == bye:
                bye_at = pings
            if w.step(alive(t) if callable(alive) else alive, pings, bye_at):
                return t
        return None

    check("창이 가려져 신호가 1분에 한 번이어도 꺼지지 않는다", play(3600, ping_every=60) is None)
    check("창 프로세스를 몰라도 1분에 한 번이면 꺼지지 않는다", play(3600, alive=False, ping_every=60) is None)
    check("확인 창 때문에 신호가 오래 끊겨도 꺼지지 않는다", play(3600, stop_ping=20) is None)
    t = play(60, bye=20)
    check("창을 닫으면 곧 꺼진다", t is not None and 24 < t < 28, t)
    check("새로 고침은 닫힌 것이 아니다", play(600, bye=20, reopen=22) is None)
    t = play(600, alive=lambda s: s < 30, stop_ping=30)
    check("창 프로세스가 죽으면 곧 꺼진다", t is not None and t < 38, t)
    check("창 프로세스가 끝나면 바로 꺼진다 (닫고 곧바로 다시 켤 때 포트가 비어 있게)", t < 32, t)
    check("이미 열린 브라우저에 맡기고 바로 끝난 경우는 계속 산다", play(3600, alive=lambda s: s < 1, ping_every=60) is None)
    t = play(600, alive=False, ping_every=0)
    check("창이 한 번도 안 열리면 꺼진다", t is not None and t < 65, t)


# ---------------------------------------------------------------- 서버
def run_server():
    root = Path(tempfile.mkdtemp(prefix="pt_game_"))
    (root / "project.godot").write_text("; fake")
    (root / "charts" / "demo").mkdir(parents=True)
    audio = bytes(range(256)) * 40
    (root / "charts" / "demo" / "song.wav").write_bytes(audio)
    launcher.State.root = root
    local = os.environ.get("LOCALAPPDATA")
    os.environ["LOCALAPPDATA"] = str(root / "local")  # 자동 보관이 사용자의 실제 폴더에 섞이지 않게
    srv = launcher.make_server(0)
    port = srv.server_address[1]
    dup = launcher.make_server(port)
    check("켜져 있는 툴과 같은 포트를 함께 쓰지 않는다 (forbidden 방지)", dup.server_address[1] != port)
    dup.server_close()
    check("이미 창이 열려 있으면 두 번 켜지 않는다", launcher.make_server(port, 1, lambda: True) is None)
    dup2 = launcher.make_server(0)
    threading.Timer(0.6, dup2.server_close).start()
    port2 = dup2.server_address[1]
    late = launcher.make_server(port2, 5)
    check("방금 닫은 툴이 끝나기를 기다렸다가 같은 포트로 켠다", late.server_address[1] == port2)
    late.server_close()
    port = srv.server_address[1]
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    base = f"http://127.0.0.1:{port}"
    tok = launcher.State.token

    def req(path, data=None, headers=None, token=True):
        url = base + path + (("&" if "?" in path else "?") + "t=" + tok if token else "")
        r = urllib.request.Request(url, data=data, headers=headers or {}, method="POST" if data is not None else "GET")
        try:
            with urllib.request.urlopen(r) as resp:
                return resp.status, resp.read(), dict(resp.headers)
        except urllib.error.HTTPError as e:
            return e.code, e.read(), dict(e.headers)

    c, b, _ = req("/api/songs", token=False)
    check("[srv] 토큰 없으면 403", c == 403)
    c, b, _ = req("/")
    check("[srv] 인덱스에 토큰 주입", c == 200 and tok.encode() in b and b"__TOKEN__" not in b)
    c, b, _ = req("/api/songs")
    songs = json.loads(b)["songs"]
    check("[srv] 곡 목록", songs and songs[0]["folder"] == "demo" and songs[0]["has_chart"] is False
          and songs[0]["charts"] == {"EZ": None, "NM": None, "HD": None})
    c, b, _ = req("/api/chart?song=..%2F..")
    check("[srv] 경로 탈출 차단", c == 400)
    ok_names = ["Don't Stop (feat. A)", "夢の果て", "A & B", "R [HD]", "100% C#", "a+b=c", "console"]
    no_names = ["", ".", "..", "../x", "a/b", "a\\b", "a:b", " a", "a ", "a.", "con", "NUL.txt", "x\n", "x" * 121]
    check("[srv] 폴더 이름: 윈도우가 받아 주는 이름은 되고, 경로/장치 이름은 안 된다",
          [n for n in ok_names if not launcher.FOLDER_RE.match(n)] == [] and [n for n in no_names if launcher.FOLDER_RE.match(n)] == [])
    c, b, _ = req("/api/chart?diff=NM&song=" + urllib.parse.quote(ok_names[0], safe=""))
    check("[srv] 괄호와 따옴표가 든 폴더도 열린다", c == 200 and json.loads(b)["ok"], b)
    c, b, _ = req("/api/chart?song=demo")
    check("[srv] 채보 없는 곡 -> chart null + 오디오 목록", json.loads(b)["chart"] is None and json.loads(b)["audio_files"] == ["song.wav"])

    good = {"meta": {"title": "한글 제목"}, "timing": [{"time": 0, "bpm": 120}], "notes": [
        {"type": "tap", "time": 0, "lane": 0}, {"type": "hold", "time": 10, "end": 20, "lane": 1},
        {"type": "flick", "time": 5, "x": 0.5, "dir": "left"},
        {"type": "field", "keys": [{"time": 0, "center": 0.5, "width": 0.3}, {"time": 9, "center": 0.5, "width": 0.3}]}]}
    c, b, _ = req("/api/chart?song=demo&diff=XX")
    check("[srv] 잘못된 난이도 400", c == 400)
    c, b, _ = req("/api/chart?song=demo&diff=NM", json.dumps(good).encode("utf-8"))
    check("[srv] 정상 저장", c == 200 and json.loads(b)["saved"] == 4, b)
    saved = json.loads((root / "charts" / "demo" / "nm.json").read_text(encoding="utf-8"))
    check("[srv] UTF-8 저장/왕복", saved["meta"]["title"] == "한글 제목")
    check("[srv] meta.difficulty = 파일 슬롯", saved["meta"]["difficulty"] == "NM")
    ez = json.loads(json.dumps(good))
    ez["meta"] = {"title": "다른 제목", "level": 2, "difficulty": "HARD"}
    ez["notes"] = ez["notes"][:1]
    c, b, _ = req("/api/chart?song=demo&diff=EZ", json.dumps(ez).encode("utf-8"))
    ez_saved = json.loads((root / "charts" / "demo" / "ez.json").read_text(encoding="utf-8"))
    check("[srv] 난이도별 파일 따로 저장", c == 200 and len(ez_saved["notes"]) == 1 and ez_saved["meta"]["difficulty"] == "EZ")
    check("[srv] 곡 정보는 다른 난이도에도 맞춤", json.loads(b)["synced"] == ["NM"]
          and json.loads((root / "charts" / "demo" / "nm.json").read_text(encoding="utf-8"))["meta"]["title"] == "다른 제목")
    saved = json.loads((root / "charts" / "demo" / "nm.json").read_text(encoding="utf-8"))
    c, b, _ = req("/api/songs")
    ch = json.loads(b)["songs"][0]["charts"]
    check("[srv] 목록에 난이도별 요약", ch["EZ"]["notes"] == 1 and ch["EZ"]["level"] == 2 and ch["NM"]["notes"] == 4 and ch["HD"] is None, ch)
    (root / "charts" / "legacy").mkdir()
    (root / "charts" / "legacy" / "chart.json").write_text(json.dumps(good), encoding="utf-8")
    c, b, _ = req("/api/chart?song=legacy&diff=NM")
    check("[srv] 예전 chart.json 은 NM 으로 열림", json.loads(b).get("legacy") is True and len(json.loads(b)["chart"]["notes"]) == 4)
    c, b, _ = req("/api/chart?song=legacy&diff=EZ")
    check("[srv] 예전 chart.json 은 EZ 로는 안 열림", json.loads(b)["chart"] is None)
    bad = json.loads(json.dumps(good))
    bad["notes"].append({"type": "tap", "time": 1, "lane": 9})
    c, b, _ = req("/api/chart?song=demo&diff=NM", json.dumps(bad).encode("utf-8"))
    check("[srv] 로더가 버릴 노트가 있으면 저장 거부(422)", c == 422, b)
    check("[srv] 거부 시 기존 파일 유지", json.loads((root / "charts" / "demo" / "nm.json").read_text(encoding="utf-8")) == saved)
    c, b, h = req("/api/chart?song=demo&diff=NM", json.dumps(good).encode("utf-8"))
    check("[srv] 덮어쓸 때 .bak 생성", (root / "charts" / "demo" / "nm.json.bak").is_file())
    nm = root / "charts" / "demo" / "nm.json"
    rev = json.loads(req("/api/chart?song=demo&diff=NM")[1])["rev"]
    c, b, _ = req(f"/api/chart?song=demo&diff=NM&rev={rev}", json.dumps(good).encode("utf-8"))
    rev2 = json.loads(b)["rev"]
    c2, b2, _ = req(f"/api/chart?song=demo&diff=NM&rev={rev2}", json.dumps(good).encode("utf-8"))
    check("[srv] 툴 안에서 이어서 저장", c == 200 and c2 == 200, b2)
    nm.write_text(nm.read_text(encoding="utf-8") + "\n", encoding="utf-8")  # 다른 프로그램이 고침
    outside = nm.read_bytes()
    c, b, _ = req(f"/api/chart?song=demo&diff=NM&rev={rev2}", json.dumps(good).encode("utf-8"))
    check("[srv] 밖에서 바뀐 채보는 말없이 덮어쓰지 않는다", c == 409 and json.loads(b)["changed"] and nm.read_bytes() == outside, b)
    c, b, h = req("/audio/demo/song.wav", headers={"Range": "bytes=10-19"})
    check("[srv] 오디오 Range 206", c == 206 and b == audio[10:20] and h["Content-Range"].startswith("bytes 10-19/"))
    c, b, h = req("/audio/demo/song.wav")
    check("[srv] 오디오 전체 200", c == 200 and b == audio)
    c, b, _ = req("/api/audio?song=demo&name=x.exe", b"abc")
    check("[srv] 오디오 확장자 제한", c == 400)
    c, b, _ = req("/api/audio?song=new_song&name=a.ogg", b"OggS")
    check("[srv] 새 곡 폴더 + 오디오 생성", c == 200 and (root / "charts" / "new_song" / "a.ogg").is_file())

    # 망가진 파일이 섞여 있어도 나머지는 그대로 쓸 수 있다
    good = json.loads((root / "charts" / "demo" / "nm.json").read_text(encoding="utf-8"))
    for name, text in {"bad1": json.dumps({**good, "notes": None, "timing": {}, "meta": 3}), "bad2": "{", "bom": "\ufeff" + json.dumps(good)}.items():
        (root / "charts" / name).mkdir()
        (root / "charts" / name / "nm.json").write_text(text, encoding="utf-8")
    c, b, _ = req("/api/songs")
    names = {s["folder"]: s["charts"]["NM"] for s in json.loads(b).get("songs", [])}
    check("[srv] 망가진 채보가 있어도 곡 목록이 나온다", c == 200 and names["demo"]["notes"] == 4 and names["bad1"]["notes"] == 0 and names["bad2"].get("broken"), b[:300])
    c, b, _ = req("/api/chart?song=bom")
    check("[srv] 메모장으로 저장한 채보(BOM)도 열린다", c == 200 and len(json.loads(b)["chart"]["notes"]) == 4, b[:200])
    drop = [{"type": "tap", "time": 1e9, "lane": 0}, {"type": "tap", "time": None, "lane": 0}, {"type": "field", "keys": [{"time": 1}, {"time": 2}]}, {"type": "hold", "time": 1, "end": "x", "lane": 0}]
    check("[srv] 게임이 버리는 노트는 저장 전에 알아챈다", sum(launcher.simulate_loader({"notes": drop}).values()) == 0 and launcher.simulate_loader({"notes": [{"type": "tap", "time": "5", "lane": 3}]})["tap"] == 1)
    for name in ("bad1", "bad2", "bom"):
        shutil.rmtree(root / "charts" / name)

    # 자동 보관
    keep = lambda n, song="demo", diff="NM": req(f"/api/keep?song={song}&diff={diff}", json.dumps({**good, "notes": good["notes"][:n]}).encode("utf-8"))
    keeps = lambda diff="NM": json.loads(req(f"/api/keeps?song=demo&diff={diff}")[1])
    before = (root / "charts" / "demo" / "nm.json").read_bytes()
    check("[보관] 처음엔 비어 있고 물어볼 것도 없다", keeps()["items"] == [] and keeps()["pending"] is False)
    c, b, _ = keep(2)
    first = json.loads(b)["name"]
    k = keeps()
    check("[보관] 저장하지 않은 작업은 다시 열 때 물어본다", c == 200 and k["pending"] is True and k["items"][0]["notes"] == 2, k)
    check("[보관] 게임 폴더의 채보는 건드리지 않는다", (root / "charts" / "demo" / "nm.json").read_bytes() == before
          and not [p for p in (root / "charts" / "demo").iterdir() if p.name.startswith("20")])
    keep(3)
    check("[보관] 3분 안에는 한 파일에 덮어쓴다", [(i["name"], i["notes"]) for i in keeps()["items"]] == [(first, 3)])
    c, b, _ = req(f"/api/keep?song=demo&diff=NM&name={first}")
    check("[보관] 되살리기", c == 200 and len(json.loads(b)["chart"]["notes"]) == 3)
    check("[보관] 난이도마다 따로", keeps("EZ")["items"] == [])
    time.sleep(0.05)
    req("/api/chart?song=demo&diff=NM", json.dumps(good).encode("utf-8"))
    k = keeps()
    check("[보관] 저장하고 나면 묻지 않는다 (목록에는 남는다)", k["pending"] is False and len(k["items"]) == 1, k)
    time.sleep(0.05)
    keep(1)
    check("[보관] 저장한 뒤에 또 고치면 다시 묻는다", keeps()["pending"] is True)
    time.sleep(0.05)
    req("/api/keep-settle?song=demo&diff=NM", b"{}")
    check("[보관] 버리기로 하면 묻지 않는다", keeps()["pending"] is False)
    c1, _, _ = keep(1, "..%2F..")
    c2, _, _ = req("/api/keep?song=demo&diff=NM&name=..%2F..%2Fconfig.json")
    c3, _, _ = req("/api/keep?song=demo&diff=NM", b"[1]")
    c4, _, _ = req("/api/keep?song=demo&diff=NM", b"{}", token=False)
    check("[보관] 이상한 곡 이름/파일 이름/내용은 거부", [c1, c2, c3, c4] == [400, 400, 400, 403], [c1, c2, c3, c4])
    kd = root / "pick"
    kd.mkdir()
    now = time.mktime((2026, 1, 2, 12, 0, 0, 0, 0, -1))
    f1 = launcher.pick_keep(kd, now)
    f1.write_text("{}")
    check("[보관] 3분이 지나면 새 파일", launcher.pick_keep(kd, now + 100) == f1 and launcher.pick_keep(kd, now + 200) != f1)
    names = [Path(time.strftime("%Y%m%d-%H%M%S", time.localtime(now - i * 180)) + "-abcd.json") for i in range(200)]
    drop = launcher.stale_keeps(names)
    left = [n for n in names if n not in drop]
    gaps = [launcher.keep_born(a) - launcher.keep_born(b) for a, b in zip(left[9:], left[10:])]
    check("[보관] 최근 것은 다 남기고 오래된 것은 드문드문, 최대 40개", left[:10] == names[:10] and len(left) == 40 and min(gaps) >= 600, len(left))
    if local is None:
        del os.environ["LOCALAPPDATA"]
    else:
        os.environ["LOCALAPPDATA"] = local
    srv.shutdown()
    shutil.rmtree(root, ignore_errors=True)


run_watch()
run_js()
run_server()
print("\n실패:", fails)
sys.exit(1 if fails else 0)
