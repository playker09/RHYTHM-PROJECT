"""튜토리얼 채보 + 수업 순서 생성 (120 BPM) -> charts/tutorial/ez.json, guide.json
오디오는: python tools/gen_metronome.py 120 45 tutorial   (게임이 앞 40초를 이음매 없이 되풀이한다)
사용법: python tools/gen_tutorial.py   (uv 를 쓰면: uv run --no-project python tools/gen_tutorial.py)

ez.json 에는 모든 단계의 노트가 차례로 들어 있고, guide.json 이 그것을 단계로 나눈다. 실제로 언제 나올지는
게임이 정한다(gameplay/tutorial_guide.gd): 못 따라온 단계는 되풀이하므로 채보의 시각은 "막힘 없이 했을 때"의 시각이다.

guide.json = {"lessons": [{...}]}  시각은 ms
  kind   keys = 레인 키를 하나씩 눌러 보기 / move = 커서를 양 끝까지 / notes = 노트 치기
  title, text   길 위에 뜨는 설명 (줄바꿈 가능)      do   화면 아래에 계속 떠 있는 할 일
  text_pad, do_pad   설정에서 "컨트롤러 사용"을 켰을 때의 문구 (없으면 위와 같다)
  from, notes, to    설명 시작 / 첫 노트의 기준 박 / 마지막 노트가 끝나는 때
  wait   처음 몇 번의 노트를 판정선에서 멈추고 기다릴지
  need   통과에 필요한 성공 비율 (0 = 늘 통과)       cue  지금 조작할 것을 노랗게 켤지
문구의 [대괄호] 안은 노란색. [A S D F] 는 화면에서 고른 키 이름으로 바뀌므로 그대로 둘 것.
"""
import json
import math
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "charts" / "tutorial"
BEAT = 500      # 처음 보는 사람도 알아볼 틈이 있게, 노트 사이는 적어도 두 박(1초), 새로 배울 때는 네 박쯤 비운다
BAR = BEAT * 4

notes = []
lessons = []
cursor = 0


def tap(b, *lanes):
    return [{"type": "tap", "time": b * BEAT, "lane": lane} for lane in lanes]


def hold(b, end, lane):
    return [{"type": "hold", "time": b * BEAT, "end": end * BEAT, "lane": lane}]


def flick(b, d):
    return [{"type": "flick", "time": b * BEAT, "x": 0.5, "dir": d}]


def field(*keys):
    return [{"type": "field", "keys": [{"time": b * BEAT, "center": c, "width": w} for b, c, w in keys]}]


def end_of(n):
    return n["keys"][-1]["time"] if n["type"] == "field" else n.get("end", n["time"])


def lesson(kind, title, text, do="", content=(), say_bars=3, bars=3, need=0.7, wait=0, cue=True, text_pad=None, do_pad=None):
    """content 의 시각은 이 단계 안에서의 박자. 노트가 없는 단계는 bars 만큼 걸리는 것으로 친다."""
    global cursor
    start = cursor
    base = start + say_bars * BAR
    last = 0
    for n in sorted(content, key=lambda x: x["keys"][0]["time"] if x["type"] == "field" else x["time"]):
        last = max(last, end_of(n))
        for k in n["keys"] if n["type"] == "field" else [n]:
            for f in ("time", "end"):
                if f in k:
                    k[f] = int(k[f] + base)
        notes.append(n)
    to = base + last if content else start + bars * BAR
    item = {"kind": kind, "title": title, "text": text, "do": do,
            "from": start, "notes": base if content else to, "to": int(to), "need": need, "wait": wait, "cue": cue}
    if text_pad:
        item["text_pad"] = text_pad
    if do_pad:
        item["do_pad"] = do_pad
    lessons.append(item)
    cursor = (math.floor(to / BAR) + 1) * BAR


lesson("keys", "왼손",
       "바닥의 노트는 [A S D F] 키로 칩니다",
       "노랗게 켜진 키를 눌러 보세요   [A S D F]",
       text_pad="바닥의 노트는 [A S D F] 버튼으로 칩니다",
       do_pad="노랗게 켜진 버튼을 눌러 보세요   [A S D F]")
lesson("move", "오른손",
       "[마우스]를 움직이면 공중의 커서가 따라옵니다",
       "화살표를 따라 커서를 [양쪽 끝]까지 옮겨 보세요",
       text_pad="[노브]를 돌리면 공중의 커서가 따라옵니다")

lesson("notes", "탭",
       "노트가 [흰 판정선에 닿으면] 같은 줄의 키를 누르세요\n지금은 누를 때까지 기다려 드립니다",
       "[A S D F]   노랗게 켜진 키를 누르세요",
       tap(0, 0) + tap(4, 1) + tap(8, 2) + tap(12, 3), wait=4,
       text_pad="노트가 [흰 판정선에 닿으면] 같은 줄의 버튼을 누르세요\n지금은 누를 때까지 기다려 드립니다",
       do_pad="[A S D F]   노랗게 켜진 버튼을 누르세요")
lesson("notes", "박자",
       "이제 멈추지 않습니다. 판정선에 [닿는 순간] 누르세요\n정확하면 PERFECT, 조금 어긋나면 GREAT",
       "[A S D F]   판정선에 닿는 순간 누르세요",
       sum((tap(b, lane) for b, lane in zip([0, 4, 8, 12, 15, 18, 21, 24], [0, 1, 2, 3, 3, 2, 1, 0])), []))
lesson("notes", "동시에",
       "나란히 오는 노트는 [두 키를 함께] 누르세요",
       "[A S D F]   켜진 키 두 개를 함께 누르세요",
       tap(0, 1, 2) + tap(4, 0, 3) + tap(8, 1, 2) + tap(12, 0, 1) + tap(16, 2, 3), wait=1, say_bars=2,
       text_pad="나란히 오는 노트는 [두 버튼을 함께] 누르세요",
       do_pad="[A S D F]   켜진 버튼 두 개를 함께 누르세요")
lesson("notes", "긴 노트",
       "긴 노트는 [끝날 때까지] 누르고 계세요\n떼는 순간은 맞추지 않아도 됩니다",
       "[A S D F]   노트가 다 지나갈 때까지 누르고 계세요",
       hold(0, 3, 1) + hold(7, 10, 2) + hold(14, 17, 0), wait=1)

lesson("notes", "따라가기",
       "커서를 [파란 영역 안에] 두고 따라가세요\n누르거나 클릭할 필요는 없습니다",
       "[마우스를 움직여] 커서를 파란 영역 안에 두세요",
       field((0, 0.5, 0.42), (5, 0.30, 0.42), (11, 0.70, 0.42), (17, 0.32, 0.40), (21, 0.5, 0.40)), wait=1,
       do_pad="[노브를 돌려] 커서를 파란 영역 안에 두세요")
lesson("notes", "튕기기",
       "화살표가 판정선에 닿을 때 그쪽으로 [휙] 움직이세요\n화면 옆의 LEFT / RIGHT 가 방향을 미리 알려 줍니다",
       "[화살표 쪽으로 마우스를 빠르게] 움직이세요",
       flick(0, "right") + flick(4, "left") + flick(9, "right") + flick(14, "left") + flick(19, "right") + flick(24, "left"), wait=2,
       text_pad="화살표가 판정선에 닿을 때 그쪽으로 [휙] 돌리세요\n화면 옆의 LEFT / RIGHT 가 방향을 미리 알려 줍니다",
       do_pad="[화살표 쪽으로 노브를 빠르게] 돌리세요")

lesson("notes", "양손",
       "왼손은 키, 오른손은 커서를 [함께] 움직입니다\n판정선 가운데를 보면 둘 다 보입니다",
       "커서는 [파란 영역 안에], 노트가 닿으면 [A S D F]",
       field((0, 0.5, 0.46), (6, 0.38, 0.46), (15, 0.62, 0.46), (22, 0.5, 0.46))
       + tap(3, 1) + tap(6, 2) + tap(9, 1) + tap(12, 2) + tap(16, 0) + tap(20, 3), need=0.6,
       text_pad="버튼과 노브를 [함께] 움직입니다\n판정선 가운데를 보면 둘 다 보입니다")
lesson("notes", "실전",
       "배운 것을 모두 이어서 해 봅시다. 이제 [노란 표시는 없습니다]\n틀려도 끝까지 이어집니다", "",
       tap(0, 0) + tap(2, 1) + tap(4, 2) + tap(6, 3)
       + tap(9, 1, 2) + tap(12, 0, 3)
       + hold(15, 18, 1) + tap(20, 2)
       + flick(23, "right") + flick(26, "left")
       + field((30, 0.5, 0.44), (36, 0.34, 0.42), (42, 0.5, 0.42)) + tap(33, 0) + tap(36, 3) + tap(39, 0)
       + tap(45, 3) + tap(47, 2) + tap(49, 1)
       + flick(52, "right") + tap(56, 1, 2), need=0.0, cue=False)

chart = {
    "meta": {"title": "Tutorial", "artist": "How to Play", "audio": "song.wav", "offset": 0, "level": 1, "difficulty": "EZ"},
    "timing": [{"time": 0, "bpm": 120}],
    "notes": notes,
}
OUT.mkdir(parents=True, exist_ok=True)
(OUT / "ez.json").write_text(json.dumps(chart, indent=1), encoding="utf-8")
(OUT / "guide.json").write_text(json.dumps({"lessons": lessons}, indent=1, ensure_ascii=False), encoding="utf-8")
print(f"tutorial: {len(notes)} notes, {len(lessons)} lessons, {lessons[-1]['to'] / 1000:.0f}s")
