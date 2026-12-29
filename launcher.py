"""RHYTHM-PROJECT 패턴 툴 런처.

exe 를 실행하면:
  1) 게임 프로젝트(project.godot 이 있는 폴더)를 찾고
  2) 127.0.0.1 에 로컬 서버를 띄워 웹 에디터(web/)와 charts/ 읽기·쓰기 API 를 제공하고
  3) Edge/Chrome 을 앱 창 모드로 열고, 창이 닫히면 함께 종료한다.

개발용: python launcher.py [--no-browser] [--root <게임 폴더>] [--port N]
"""
import argparse
import hashlib
import json
import math
import mimetypes
import os
import re
import secrets
import shutil
import subprocess
import sys
import threading
import time
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

APP_NAME = "RhythmPatternTool"
WINDOW_TITLE = "RHYTHM 패턴 툴"  # web/index.html 의 제목과 같아야 한다
PREFERRED_PORT = 47653  # 포트가 고정이어야 브라우저 localStorage(설정)가 유지된다
LANE_COUNT = 4
TIME_MAX_MS = 3600000  # 이보다 늦은 노트는 게임이 버린다 (GameConst.TIME_MAX_MS)
AUDIO_EXT = {".wav", ".ogg", ".mp3"}
MAX_UPLOAD = 200 * 1024 * 1024
# 윈도우가 받아 주는 폴더 이름이면 된다 (괄호, 작은따옴표, 일본어...). 앞뒤 공백/마침표와 장치 이름만 막는다. web/app.js 의 badFolder 와 같게
FOLDER_RE = re.compile(r'^(?![ .])(?!(?:con|prn|aux|nul|com\d|lpt\d)(?:\.|$))[^<>:"/\\|?*\x00-\x1f]{1,120}(?<![ .])\Z', re.I)
# 난이도 슬롯 = 곡 폴더 안 채보 파일 (게임 core/chart_loader.gd 의 DIFFS / DIFF_FILES 와 같게)
DIFFS = ["EZ", "NM", "HD"]
DIFF_FILES = {"EZ": "ez.json", "NM": "nm.json", "HD": "hd.json"}
LEGACY_FILE = "chart.json"  # 난이도 도입 전 단일 채보. NM 이 없을 때만 NM 으로 불러온다
KEEP_NAME = re.compile(r"^\d{8}-\d{6}-[0-9a-f]{4}\.json$")  # 자동 보관 파일: 처음 만든 시각 + 이번 실행 표시
KEEP_SPAN = 180     # 이 시간(초) 안의 보관은 한 파일에 덮어쓴다
KEEP_RECENT = 10    # 최근 것은 모두 남기고,
KEEP_GAP = 600      # 그보다 오래된 것은 이 간격(초)으로 하나씩만
KEEP_MAX = 40
SHARED_META = ("title", "artist", "audio")  # 저장하면 같은 곡의 다른 난이도 파일에도 맞춘다

# 오디오 포맷 (Windows 레지스트리가 비어 있는 PC 대비)
mimetypes.add_type("audio/wav", ".wav")
mimetypes.add_type("audio/ogg", ".ogg")
mimetypes.add_type("audio/mpeg", ".mp3")
mimetypes.add_type("text/javascript", ".js")


def resource_dir() -> Path:
    """PyInstaller onefile 에서는 압축 해제된 임시 폴더, 개발 시에는 이 파일 옆."""
    return Path(getattr(sys, "_MEIPASS", Path(__file__).resolve().parent))


def app_dir() -> Path:
    """exe(또는 스크립트)가 놓인 폴더."""
    if getattr(sys, "frozen", False):
        return Path(sys.executable).resolve().parent
    return Path(__file__).resolve().parent


def data_dir() -> Path:
    base = Path(os.environ.get("LOCALAPPDATA") or Path.home() / ".config")
    d = base / APP_NAME
    d.mkdir(parents=True, exist_ok=True)
    return d


# ---------------------------------------------------------------- 게임 프로젝트
def is_game_root(p: Path) -> bool:
    return (p / "project.godot").is_file()


def find_game_root(cli_root: str = "") -> Path | None:
    """우선순위: 인자 > 저장된 설정 > exe 주변(자신/상위/형제 RHYTHM-PROJECT)."""
    if cli_root and is_game_root(Path(cli_root)):
        return Path(cli_root).resolve()
    cfg = data_dir() / "config.json"
    if cfg.is_file():
        try:
            saved = Path(json.loads(cfg.read_text(encoding="utf-8")).get("project_root", ""))
            if saved and is_game_root(saved):
                return saved.resolve()
        except (OSError, ValueError):
            pass
    start = app_dir()
    cands = [start, *list(start.parents)[:4]]
    for base in list(cands):
        cands.append(base / "RHYTHM-PROJECT")
        cands.append(base / "rhythm-project")
    for c in cands:
        if is_game_root(c):
            return c.resolve()
    return None


def save_game_root(p: Path) -> None:
    (data_dir() / "config.json").write_text(json.dumps({"project_root": str(p)}, ensure_ascii=False), encoding="utf-8")


# ---------------------------------------------------------------- ChartLoader 모사
def simulate_loader(root: dict) -> dict:
    """core/chart_loader.gd 의 파싱 규칙을 그대로 따라, 로더가 살려 두는 노트 수를 센다."""

    def num(v):  # ChartLoader._num: 숫자 또는 숫자로 읽히는 글자
        try:
            x = float(v) if isinstance(v, (int, float, str)) and not isinstance(v, bool) else math.nan
        except (ValueError, OverflowError):
            x = math.nan
        return x if math.isfinite(x) else math.nan

    def at(v):  # ChartLoader._time
        return num(v) if abs(num(v)) <= TIME_MAX_MS else math.nan

    def key_ok(k):
        return isinstance(k, dict) and all(not math.isnan(num(k.get(x))) for x in ("center", "width")) and not math.isnan(at(k.get("time")))

    kept = {"tap": 0, "hold": 0, "flick": 0, "field": 0}
    for d in as_list(root.get("notes")):
        if not isinstance(d, dict):
            continue
        kind, start = str(d.get("type", "")), at(d.get("time"))
        lane_ok = 0 <= num(d.get("lane")) < LANE_COUNT
        if (kind == "tap" and not math.isnan(start) and lane_ok
                or kind == "hold" and at(d.get("end")) > start and lane_ok
                or kind == "flick" and not math.isnan(start)
                or kind == "field" and len(as_list(d.get("keys"))) >= 2 and all(key_ok(k) for k in d["keys"])):
            kept[kind] += 1
    return kept


def as_list(v) -> list:
    return v if isinstance(v, list) else []


# ---------------------------------------------------------------- 게임 설정 (user://settings.cfg)
def read_game_settings(root: Path | None) -> dict | None:
    """게임이 저장한 설정에서 테스트에 쓸 값(hispeed / sensitivity / field_grace_ms)만 읽는다. 없으면 None."""
    if root is None:
        return None
    try:
        proj = (root / "project.godot").read_text(encoding="utf-8")
    except OSError:
        return None
    m = re.search(r'^config/name="([^"]*)"', proj, re.M)
    appdata = os.environ.get("APPDATA")
    if not m or not appdata:
        return None
    # 게임 이름을 바꿔도 저장 폴더는 그대로 두려고 project.godot 이 폴더를 따로 정해 둘 수 있다 (%APPDATA% 아래 경로)
    custom = re.search(r'^config/custom_user_dir_name="([^"]+)"', proj, re.M)
    if custom and re.search(r"^config/use_custom_user_dir=true", proj, re.M):
        cfg = Path(appdata) / custom.group(1) / "settings.cfg"
    else:
        cfg = Path(appdata) / "Godot" / "app_userdata" / m.group(1) / "settings.cfg"
    if not cfg.is_file():
        return None
    out, section = {}, ""
    for line in cfg.read_text(encoding="utf-8", errors="replace").splitlines():
        line = line.strip()
        if line.startswith("["):
            section = line.strip("[]")
            continue
        k, _, v = line.partition("=")
        key = f"{section}/{k.strip()}"
        if key in ("play/hispeed", "input/sensitivity", "play/field_grace_ms"):
            try:
                out[k.strip()] = float(v)
            except ValueError:
                pass
    return out


# ---------------------------------------------------------------- 자동 보관
KEEP_LOCK = threading.Lock()


def keep_files(k: Path) -> list:
    """보관 파일들, 최근 것부터."""
    return sorted((f for f in k.iterdir() if KEEP_NAME.match(f.name)), reverse=True) if k.is_dir() else []


def keep_born(f: Path) -> float:
    return time.mktime(time.strptime(f.name[:15], "%Y%m%d-%H%M%S"))


def pick_keep(k: Path, now: float) -> Path:
    """이번에 쓸 파일. 이번 실행에서 KEEP_SPAN 초 안에 만든 것이 있으면 거기에 덮어쓰고, 아니면 새로 만든다."""
    tag = hashlib.sha1(State.token.encode()).hexdigest()[:4]
    for f in keep_files(k)[:1]:
        if f.stem.endswith(tag) and 0 <= now - keep_born(f) < KEEP_SPAN:
            return f
    return k / f"{time.strftime('%Y%m%d-%H%M%S', time.localtime(now))}-{tag}.json"


def stale_keeps(files: list) -> list:
    """지울 것들: 최근 KEEP_RECENT 개 뒤로는 KEEP_GAP 초마다 하나만 남기고, 모두 KEEP_MAX 개까지."""
    kept, drop = files[:KEEP_RECENT], []
    for f in files[KEEP_RECENT:]:
        if len(kept) < KEEP_MAX and keep_born(kept[-1]) - keep_born(f) >= KEEP_GAP:
            kept.append(f)
        else:
            drop.append(f)
    return drop


def settle_keeps(k: Path | None) -> None:
    """지금까지 보관한 것은 저장했거나 버린 것이라고 적어 둔다 (다음에 열 때 되살릴지 묻지 않는다)."""
    if k is not None and k.is_dir():
        (k / "settled").write_text(repr(time.time()))


# ---------------------------------------------------------------- HTTP 서버
class State:
    root: Path | None = None
    token = secrets.token_urlsafe(16)
    pings = 0       # 창이 보낸 신호 수
    bye_at = None   # 창이 닫힌다고 알렸을 때의 pings (새로 고침이면 곧 신호가 더 온다)
    port = 0
    dev = False


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server_version = "PatternTool/1.0"

    def log_message(self, fmt, *args):  # 콘솔 없는 exe 에서 stderr 가 없을 수 있다
        pass

    def handle(self):
        try:
            super().handle()
        except (ConnectionError, TimeoutError):
            pass  # 브라우저가 연결을 먼저 끊은 경우(시킹, 창 닫기)

    # ---- 공통
    def _send(self, code, body=b"", ctype="application/json; charset=utf-8", extra=None):
        if isinstance(body, (dict, list)):
            body = json.dumps(body, ensure_ascii=False).encode("utf-8")
        elif isinstance(body, str):
            body = body.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def _err(self, code, msg):
        self._send(code, {"ok": False, "error": msg})

    def _authorized(self, q) -> bool:
        host = (self.headers.get("Host") or "").split(":")[0]
        if host not in ("127.0.0.1", "localhost"):
            return False
        return secrets.compare_digest(q.get("t", [""])[0], State.token)

    def _body(self) -> bytes | None:
        n = int(self.headers.get("Content-Length") or 0)
        if n > MAX_UPLOAD:
            return None
        return self.rfile.read(n) if n else b""

    def _charts_dir(self) -> Path | None:
        return State.root / "charts" if State.root else None

    def _song_dir(self, folder: str) -> Path | None:
        d = self._charts_dir()
        if d is None or not FOLDER_RE.match(folder or ""):
            return None
        return d / folder

    # ---- 라우팅
    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        self._guard(self._get)

    def do_POST(self):
        self._guard(self._post)

    def _guard(self, fn):
        """예상 못 한 오류(망가진 파일, 쓸 수 없는 폴더 등)도 연결을 끊지 않고 이유를 알려 준다."""
        try:
            fn()
        except (ConnectionError, TimeoutError):
            raise
        except Exception as e:
            self._err(500, f"처리하지 못했습니다 ({type(e).__name__}: {e})")

    def _get(self):
        u = urllib.parse.urlparse(self.path)
        q = urllib.parse.parse_qs(u.query)
        path = urllib.parse.unquote(u.path)

        if path in ("/", "/index.html"):
            if not self._authorized(q):  # 예전 창을 새로 고친 경우 등
                return self._send(403, "<!doctype html><meta charset=utf-8><title>패턴 툴</title><body style='background:#12141c;color:#dfe4f2;font:16px/1.8 sans-serif;padding:60px'>"
                                       "이 창은 지금 켜진 패턴 툴의 창이 아닙니다.<br>이 창을 닫고 PatternTool.exe 를 다시 켜 주세요.", "text/html; charset=utf-8")
            html = (resource_dir() / "web" / "index.html").read_text(encoding="utf-8")
            html = html.replace("__TOKEN__", State.token)
            return self._send(200, html, "text/html; charset=utf-8")

        if State.dev and path.startswith("/dev/"):  # --dev: tests/ 폴더의 UI 셀프테스트 제공
            f = (app_dir() / "tests" / Path(path[len("/dev/"):]).name)
            if not f.is_file():
                return self._err(404, "not found")
            return self._send(200, f.read_bytes(), "text/javascript; charset=utf-8")

        if path.startswith("/static/"):
            f = (resource_dir() / "web" / path[len("/static/"):]).resolve()
            web = (resource_dir() / "web").resolve()
            if web not in f.parents or not f.is_file():
                return self._err(404, "not found")
            return self._send(200, f.read_bytes(), mimetypes.guess_type(f.name)[0] or "application/octet-stream")

        if not self._authorized(q):
            return self._err(403, "forbidden")

        if path == "/api/state":
            return self._send(200, {
                "ok": True,
                "root": str(State.root) if State.root else None,
                "has_charts_dir": bool(State.root and (State.root / "charts").is_dir()),
            })
        if path == "/api/game-settings":
            return self._send(200, {"ok": True, "settings": read_game_settings(State.root)})
        if path == "/api/songs":
            return self._send(200, {"ok": True, "songs": self._list_songs()})
        if path == "/api/chart":
            return self._get_chart(q.get("song", [""])[0], q.get("diff", ["NM"])[0])
        if path == "/api/keeps":
            return self._list_keeps(q.get("song", [""])[0], q.get("diff", ["NM"])[0])
        if path == "/api/keep":
            return self._get_keep(q.get("song", [""])[0], q.get("diff", ["NM"])[0], q.get("name", [""])[0])
        if path.startswith("/audio/"):
            return self._get_audio(path[len("/audio/"):])
        self._err(404, "not found")

    def _post(self):
        u = urllib.parse.urlparse(self.path)
        q = urllib.parse.parse_qs(u.query)
        path = urllib.parse.unquote(u.path)
        if not self._authorized(q):
            return self._err(403, "forbidden")
        body = self._body()
        if body is None:
            return self._err(413, "too large")

        if State.dev and path == "/api/devlog":  # --dev: 실시간 시간이 필요한 디버그 로그 수집
            with (data_dir() / "devlog.txt").open("ab") as fh:
                fh.write(body + b"\n")
            return self._send(200, {"ok": True})
        if path == "/api/ping":
            State.pings += 1
            return self._send(200, {"ok": True})
        if path == "/api/bye":  # 창이 닫히거나 새로 고침될 때
            State.bye_at = State.pings
            return self._send(200, {"ok": True})
        if path == "/api/chart":
            return self._save_chart(q.get("song", [""])[0], q.get("diff", ["NM"])[0], body, q.get("rev", [""])[0])
        if path == "/api/keep":
            return self._keep_chart(q.get("song", [""])[0], q.get("diff", ["NM"])[0], body)
        if path == "/api/keep-settle":  # 보관해 둔 것을 되살리지 않기로 했다 (목록에는 남는다)
            k = self._keep_dir(q.get("song", [""])[0], q.get("diff", ["NM"])[0])
            if k is None:
                return self._err(400, "잘못된 곡 폴더 이름")
            settle_keeps(k)
            return self._send(200, {"ok": True})
        if path == "/api/audio":
            return self._save_audio(q.get("song", [""])[0], q.get("name", [""])[0], body)
        if path == "/api/browse-root":
            return self._browse_root()
        if path == "/api/set-root":
            try:
                p = Path(json.loads(body.decode("utf-8")).get("path", ""))
            except ValueError:
                return self._err(400, "bad json")
            if not is_game_root(p):
                return self._err(400, "project.godot 이 있는 폴더가 아닙니다")
            State.root = p.resolve()
            save_game_root(State.root)
            return self._send(200, {"ok": True, "root": str(State.root)})
        self._err(404, "not found")

    # ---- API 구현
    @staticmethod
    def _rev(f: Path) -> str:
        """파일 내용의 표시. 툴이 연 뒤에 밖에서 바뀌었는지 저장할 때 견준다."""
        return hashlib.sha1(f.read_bytes()).hexdigest()[:16] if f.is_file() else "none"

    @staticmethod
    def _read_json(f: Path):
        data = json.loads(f.read_text(encoding="utf-8-sig"))  # 메모장으로 저장한 파일(BOM)도 읽는다
        if not isinstance(data, dict):
            raise ValueError("최상위가 객체가 아닙니다")
        return data

    def _list_songs(self):
        """곡 폴더마다 난이도별 채보 요약. charts[diff] = {level, notes} 또는 None(파일 없음)."""
        out = []
        cd = self._charts_dir()
        if not cd or not cd.is_dir():
            return out
        for d in sorted(p for p in cd.iterdir() if p.is_dir()):
            item = {"folder": d.name, "has_chart": False, "title": d.name, "artist": "", "bpm": 0,
                    "charts": {k: None for k in DIFFS}, "legacy": (d / LEGACY_FILE).is_file()}
            for diff in DIFFS:
                f = d / DIFF_FILES[diff]
                if not f.is_file():
                    continue
                try:
                    data = self._read_json(f)
                except (OSError, ValueError):
                    item["charts"][diff] = {"broken": True, "level": 0, "notes": 0}
                    continue
                meta = data.get("meta", {}) if isinstance(data.get("meta"), dict) else {}
                timing = as_list(data.get("timing"))
                item["charts"][diff] = {"level": meta.get("level", 0), "notes": len(as_list(data.get("notes")))}
                if not item["has_chart"]:
                    item.update(
                        has_chart=True,
                        title=str(meta.get("title") or d.name),
                        artist=str(meta.get("artist", "")),
                        bpm=timing[0].get("bpm", 0) if timing and isinstance(timing[0], dict) else 0,
                    )
            out.append(item)
        return out

    def _get_chart(self, folder, diff):
        d = self._song_dir(folder)
        if d is None:
            return self._err(400, "잘못된 곡 폴더 이름")
        if diff not in DIFFS:
            return self._err(400, "난이도는 EZ / NM / HD 중 하나입니다")
        f = d / DIFF_FILES[diff]
        rev = self._rev(f)
        audio = sorted(p.name for p in d.iterdir() if p.suffix.lower() in AUDIO_EXT) if d.is_dir() else []
        legacy = False
        if not f.is_file() and diff == "NM" and (d / LEGACY_FILE).is_file():
            f, legacy = d / LEGACY_FILE, True
        if not f.is_file():
            return self._send(200, {"ok": True, "chart": None, "audio_files": audio, "rev": rev})
        try:
            data = self._read_json(f)
        except (OSError, ValueError) as e:
            return self._err(500, f"{f.name} 을 읽을 수 없습니다: {e}")
        return self._send(200, {"ok": True, "chart": data, "audio_files": audio, "legacy": legacy, "rev": rev})

    def _save_chart(self, folder, diff, body, rev=""):
        """rev = 열었을 때(또는 지난번 저장 때) 받은 표시. 지금 파일과 다르면 저장하지 않고 알린다. 비어 있으면 묻지 않고 덮어쓴다."""
        d = self._song_dir(folder)
        if d is None:
            return self._err(400, "잘못된 곡 폴더 이름")
        if diff not in DIFFS:
            return self._err(400, "난이도는 EZ / NM / HD 중 하나입니다")
        try:
            data = json.loads(body.decode("utf-8"))
        except ValueError:
            return self._err(400, "JSON 이 아닙니다")
        if not isinstance(data, dict):
            return self._err(400, "최상위는 객체여야 합니다")
        sent = len(as_list(data.get("notes")))
        kept = simulate_loader(data)
        survived = sum(kept.values())
        if survived != sent:
            return self._err(422, f"로더가 노트 {sent - survived}개를 버립니다 (저장 {sent} → 로드 {survived}). 저장하지 않았습니다.")
        if rev and rev != self._rev(d / DIFF_FILES[diff]):
            return self._send(409, {"ok": False, "changed": True, "error": f"{DIFF_FILES[diff]} 이 툴 밖에서 바뀌었습니다"})
        if not isinstance(data.get("meta"), dict):
            data["meta"] = {}
        data["meta"]["difficulty"] = diff  # 난이도 이름은 파일(슬롯)이 기준
        d.mkdir(parents=True, exist_ok=True)
        self._write_json(d / DIFF_FILES[diff], data)
        settle_keeps(self._keep_dir(folder, diff))
        synced = self._sync_shared_meta(d, diff, data["meta"])
        return self._send(200, {"ok": True, "saved": sent, "kept": kept, "synced": synced, "rev": self._rev(d / DIFF_FILES[diff])})

    @staticmethod
    def _write_json(f: Path, data: dict) -> None:
        """이전 파일은 .bak 으로 남기고 임시 파일을 거쳐 원자적으로 교체한다."""
        if f.is_file():
            shutil.copyfile(f, f.with_name(f.name + ".bak"))
        tmp = f.with_name(f.name + ".tmp")
        tmp.write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")
        os.replace(tmp, f)

    def _sync_shared_meta(self, d: Path, diff: str, meta: dict) -> list:
        """곡 정보(title/artist/audio)를 같은 폴더의 다른 난이도 파일에 맞춘다. 바꾼 난이도 목록을 돌려준다."""
        synced = []
        for other in DIFFS:
            f = d / DIFF_FILES[other]
            if other == diff or not f.is_file():
                continue
            try:
                data = self._read_json(f)
            except (OSError, ValueError):
                continue
            om = data.get("meta") if isinstance(data.get("meta"), dict) else {}
            if all(om.get(k) == meta.get(k) for k in SHARED_META):
                continue
            om.update({k: meta.get(k, "") for k in SHARED_META})
            data["meta"] = om
            self._write_json(f, data)
            synced.append(other)
        return synced

    # ---- 자동 보관: 저장하지 않은 작업을 게임 폴더 밖(%LOCALAPPDATA%)에 따로 둔다
    def _keep_dir(self, folder, diff) -> Path | None:
        if self._song_dir(folder) is None or diff not in DIFFS:
            return None
        return data_dir() / "autosave" / hashlib.sha1(str(State.root).lower().encode("utf-8")).hexdigest()[:10] / folder / diff

    def _keep_chart(self, folder, diff, body):
        k = self._keep_dir(folder, diff)
        if k is None:
            return self._err(400, "잘못된 곡 폴더 이름")
        try:
            data = json.loads(body.decode("utf-8"))
        except ValueError:
            return self._err(400, "JSON 이 아닙니다")
        if not isinstance(data, dict) or not isinstance(data.get("notes"), list):
            return self._err(400, "채보가 아닙니다")
        with KEEP_LOCK:
            k.mkdir(parents=True, exist_ok=True)
            f = pick_keep(k, time.time())
            tmp = f.with_name(f.name + ".tmp")
            tmp.write_bytes(body)
            os.replace(tmp, f)
            for old in stale_keeps(keep_files(k)):
                old.unlink(missing_ok=True)
        return self._send(200, {"ok": True, "name": f.name})

    def _list_keeps(self, folder, diff):
        k = self._keep_dir(folder, diff)
        if k is None:
            return self._err(400, "잘못된 곡 폴더 이름")
        items = []
        for f in keep_files(k):
            try:
                items.append({"name": f.name, "time": round(f.stat().st_mtime * 1000), "notes": len(as_list(self._read_json(f).get("notes")))})
            except (OSError, ValueError):
                continue
        items.sort(key=lambda i: -i["time"])
        try:
            settled = float((k / "settled").read_text())
        except (OSError, ValueError):
            settled = 0.0
        return self._send(200, {"ok": True, "items": items, "pending": bool(items) and items[0]["time"] / 1000 > settled + 0.01})

    def _get_keep(self, folder, diff, name):
        k = self._keep_dir(folder, diff)
        if k is None or not KEEP_NAME.match(name):
            return self._err(400, "잘못된 이름")
        try:
            return self._send(200, {"ok": True, "chart": self._read_json(k / name)})
        except (OSError, ValueError) as e:
            return self._err(404, f"보관한 채보를 읽을 수 없습니다: {e}")

    def _save_audio(self, folder, name, body):
        d = self._song_dir(folder)
        if d is None:
            return self._err(400, "잘못된 곡 폴더 이름")
        name = Path(name).name
        if Path(name).suffix.lower() not in AUDIO_EXT or not name:
            return self._err(400, "wav / ogg / mp3 만 가능합니다")
        d.mkdir(parents=True, exist_ok=True)
        (d / name).write_bytes(body)
        return self._send(200, {"ok": True, "name": name})

    def _get_audio(self, rel):
        parts = rel.split("/", 1)
        if len(parts) != 2:
            return self._err(404, "not found")
        d = self._song_dir(parts[0])
        if d is None:
            return self._err(400, "bad folder")
        f = (d / Path(parts[1]).name)
        if f.suffix.lower() not in AUDIO_EXT or not f.is_file():
            return self._err(404, "audio not found")
        size = f.stat().st_size
        ctype = mimetypes.guess_type(f.name)[0] or "application/octet-stream"
        rng = self.headers.get("Range")
        start, end, code = 0, size - 1, 200
        if rng:
            m = re.match(r"bytes=(\d*)-(\d*)", rng)
            if m:
                if m.group(1):
                    start = int(m.group(1))
                    end = int(m.group(2)) if m.group(2) else size - 1
                elif m.group(2):
                    start = max(0, size - int(m.group(2)))
                end = min(end, size - 1)
                if start > end:
                    return self._send(416, b"", extra={"Content-Range": f"bytes */{size}"})
                code = 206
        length = end - start + 1
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Length", str(length))
        self.send_header("Cache-Control", "no-store")
        if code == 206:
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        self.end_headers()
        if self.command == "HEAD":
            return
        try:
            with f.open("rb") as fh:
                fh.seek(start)
                left = length
                while left > 0:
                    chunk = fh.read(min(65536, left))
                    if not chunk:
                        break
                    self.wfile.write(chunk)
                    left -= len(chunk)
        except (BrokenPipeError, ConnectionResetError, OSError):
            pass  # 브라우저가 시킹하며 연결을 끊는 정상 상황

    def _browse_root(self):
        try:
            import tkinter
            from tkinter import filedialog

            tk = tkinter.Tk()
            tk.withdraw()
            tk.attributes("-topmost", True)
            path = filedialog.askdirectory(title="게임 프로젝트 폴더 선택 (project.godot 이 있는 곳)")
            tk.destroy()
        except Exception as e:  # tkinter 가 없는 환경
            return self._err(500, f"폴더 선택 창을 열 수 없습니다: {e}")
        if not path:
            return self._send(200, {"ok": False, "cancelled": True})
        p = Path(path)
        if not is_game_root(p):
            return self._err(400, "선택한 폴더에 project.godot 이 없습니다")
        State.root = p.resolve()
        save_game_root(State.root)
        return self._send(200, {"ok": True, "root": str(State.root)})


# ---------------------------------------------------------------- 브라우저
def find_browser() -> str | None:
    pf = [os.environ.get("ProgramFiles", r"C:\Program Files"), os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)"),
          os.environ.get("LOCALAPPDATA", "")]
    rels = [r"Microsoft\Edge\Application\msedge.exe", r"Google\Chrome\Application\chrome.exe"]
    for rel in rels:
        for base in pf:
            if base and (Path(base) / rel).is_file():
                return str(Path(base) / rel)
    return shutil.which("msedge") or shutil.which("chrome")


def open_app_window(url: str):
    """앱 모드(주소창 없는 창)로 연다. 전용 프로필을 쓰므로 프로세스 종료 = 창 닫힘."""
    exe = find_browser()
    if not exe:
        import webbrowser

        webbrowser.open(url)
        return None
    profile = data_dir() / "profile"
    return subprocess.Popen([
        exe, f"--app={url}", f"--user-data-dir={profile}", "--window-size=1500,920",
        "--no-first-run", "--no-default-browser-check", "--autoplay-policy=no-user-gesture-required",
    ])


class Server(ThreadingHTTPServer):
    daemon_threads = True
    # 파이썬 기본값(True)이면 윈도우에서는 두 프로그램이 같은 포트를 함께 열 수 있다. 그러면 나중에 켠 창이 먼저 켠
    # 프로그램에 연결돼 {"error": "forbidden"} 만 보인다.
    allow_reuse_address = False


def make_server(port: int, wait: float = 0.0, found=lambda: False):
    """port 로 서버를 연다. 이미 쓰는 중이면 wait 초까지 기다리고(방금 닫은 툴이 끝나는 중), 그래도 안 되면 아무 포트나.
    기다리는 동안 found() 가 True 면(이미 켜진 툴이 있으면) None."""
    end = time.time() + wait
    while True:
        try:
            return Server(("127.0.0.1", port), Handler)
        except OSError:
            if found():
                return None
            if time.time() >= end:
                break
            time.sleep(0.2)
    return Server(("127.0.0.1", 0), Handler)


def show_open_window() -> bool:
    """이미 열려 있는 패턴 툴 창이 있으면 앞으로 가져오고 True."""
    if sys.platform != "win32":
        return False
    import ctypes
    from ctypes import wintypes

    u = ctypes.WinDLL("user32")
    proto = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    u.EnumWindows.argtypes = [proto, wintypes.LPARAM]
    for f in (u.IsWindowVisible, u.IsIconic, u.SetForegroundWindow):
        f.argtypes = [wintypes.HWND]
    u.ShowWindow.argtypes = [wintypes.HWND, ctypes.c_int]
    u.GetWindowTextW.argtypes = u.GetClassNameW.argtypes = [wintypes.HWND, wintypes.LPWSTR, ctypes.c_int]
    hit = []

    def each(h, _):
        name, title = ctypes.create_unicode_buffer(64), ctypes.create_unicode_buffer(256)
        u.GetClassNameW(h, name, 64)
        u.GetWindowTextW(h, title, 256)
        if u.IsWindowVisible(h) and name.value.startswith("Chrome_WidgetWin") and title.value.removeprefix("* ").startswith(WINDOW_TITLE):
            hit.append(h)
        return True

    u.EnumWindows(proto(each), 0)
    if not hit:
        return False
    if u.IsIconic(hit[0]):
        u.ShowWindow(hit[0], 9)  # 최소화돼 있으면 되돌린다
    u.SetForegroundWindow(hit[0])
    return True


class Watch:
    """창이 닫혔는지 판단한다. 0.5초마다 step() 을 부르고, True 면 끝낸다.

    신호(ping)가 끊긴 것만으로는 닫힌 것이 아니다: 브라우저는 가려지거나 최소화된 창의 타이머를 1분에 한 번으로 줄이고,
    확인 창이 떠 있거나 PC 가 절전이면 아예 멈춘다. 그래서 창이 직접 알린 것(bye)이나 창 프로세스의 종료로 판단한다.
    시간은 실제 시각이 아니라 step 횟수로 잰다(절전에서 깨어나도 갑자기 늘지 않게).
    """
    STEP = 0.5
    BYE = 5            # 닫힌다는 알림 뒤 이만큼 신호가 없으면 닫힌 것 (새로 고침이면 바로 다시 온다)
    GONE = 180         # 창 프로세스를 알 수 없을 때(이미 열린 브라우저에 맡긴 경우) 신호를 기다리는 시간
    OURS = 5           # 창 프로세스가 신호를 받으며 이만큼 살아 있었으면 그 프로세스가 곧 창이다 (맡긴 경우는 바로 끝난다)
    NEVER = 60         # 한 번도 신호가 없을 때

    def __init__(self):
        self.quiet = self.bye = self.hosted = 0.0
        self.pings = 0

    def step(self, alive: bool, pings: int, bye_at) -> bool:
        """alive = 우리가 띄운 창 프로세스가 살아 있는지"""
        self.quiet = 0.0 if pings != self.pings else self.quiet + self.STEP
        self.pings = pings
        self.bye = self.bye + self.STEP if bye_at is not None and pings <= bye_at else 0.0
        if self.bye > self.BYE:
            return True
        if alive:
            self.hosted += self.STEP if pings else 0.0
            return False
        return self.hosted >= self.OURS or self.quiet > (self.GONE if pings else self.NEVER)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default="")
    ap.add_argument("--port", type=int, default=PREFERRED_PORT)
    ap.add_argument("--no-browser", action="store_true")
    ap.add_argument("--dev", action="store_true", help="UI 셀프테스트(tests/)를 제공")
    args = ap.parse_args()
    State.dev = args.dev

    State.root = find_game_root(args.root)
    srv = make_server(args.port, 0 if args.no_browser else 10, show_open_window)
    if srv is None:  # 이미 켜져 있다: 그 창을 앞으로 가져왔으니 끝낸다
        return
    State.port = srv.server_address[1]
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    url = f"http://127.0.0.1:{State.port}/?t={State.token}"
    print(url, flush=True)
    print("game root:", State.root, flush=True)
    try:  # 콘솔 없는 exe 에서도 디버그할 수 있게
        (data_dir() / "last_url.txt").write_text(url + "\n" + str(State.root), encoding="utf-8")
    except OSError:
        pass

    proc = None if args.no_browser else open_app_window(url)
    watch = Watch()
    try:
        while not watch.step(proc is not None and proc.poll() is None, State.pings, State.bye_at):
            time.sleep(Watch.STEP)
    except KeyboardInterrupt:
        pass
    srv.shutdown()


if __name__ == "__main__":
    main()
