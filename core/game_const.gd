class_name GameConst
## 조정이 잦은 상수는 여기에 모은다.

# 판정
const PERFECT_MS := 35.0
const GREAT_MS := 70.0
const GREAT_WEIGHT := 0.7           # 점수 비율 (PERFECT = 1.0)
const MAX_SCORE := 1000000
# 탭/긴 노트/Flick 은 이만큼 늦게 친 것을 딱 맞은 것으로 본다 (판정 폭이 아니라 위치. 0 = 곡 시계 그대로. Field 는 늘 그대로).
# 노래는 곡 시계보다 약 45ms 늦게 들린다. 들리는 박자에 맞춰 치는 사람은 0 이면 MISS 가 많고,
# 노트가 선에 닿는 순간에 치는 익숙한 사람은 35 면 너무 일찍 누른 것이 되어 MISS 가 많다. 그 사이로 잡았다.
# 결과 화면의 평균이 여러 사람에게서 계속 느림이면 늘리고, 빠름이면 줄인다.
const LANE_LATE_MS := 20.0
const OFFSET_MAX_MS := 200.0         # 싱크 오프셋은 이 값의 - 부터 + 까지 (설정, 싱크 맞추기)

# 구조
# Flick
const FLICK_WINDOW_MS := 130.0      # 노트 시각 +-이 안에서 통과해야 성공 (PERFECT_MS 이내면 PERFECT, 나머지 GREAT)
const FLICK_MIN_SPEED := 1.0        # 최소 커서 속도 (0~1 단위/초). 미세한 흔들림 무시용

const FLICK_X_MARGIN := 0.04         # 플릭 폭 좌우 여유 (0~1 단위). 가장자리 근처까지만 가도 인정
const FLICK_DEFAULT_WIDTH := 0.55    # 채보에 width 가 없는 플릭의 폭 (0~1 단위, 패턴 툴 core.js 의 K 와 같다)
const FLICK_MIN_WIDTH := 0.1

# Hold
const HOLD_RELEASE_GRACE_MS := 150.0  # 키를 뗀 뒤 이 시간 안의 Hold tick 은 눌린 것으로 친다 (끝 직전에 일찍 떼거나 잠깐 미끄러져도 MISS 아님. 툴 core.js 의 K 와 같다)

const LANE_COUNT := 4
const TICK_BEAT_FRACTION := 0.125   # Field/Hold tick 간격 (1/8박)
# 이보다 크면 잘못 적은 것으로 보고 버린다 (tick 이 셀 수 없이 많아져 게임이 멈춘다. 툴 core.js 의 K 와 같다)
const BPM_MAX := 1000.0
const TIME_MAX_MS := 3600000.0

# 3D 하이웨이 (단위: m)
const LANE_WIDTH := 1.1
const SCROLL_UNITS_PER_SEC := 16.0  # hispeed 1.0 기준 노트 속도
const HISPEED_MIN := 0.5            # 배속 범위와 한 칸
const HISPEED_MAX := 8.0
const HISPEED_STEP := 0.1
const VIEW_DEPTH := 34.0            # 판정선에서 화면 안쪽으로 보이는 거리
const AIR_Y := 1.5                  # 공중 Field 평면 높이
const AIR_Z := 1.0                  # 공중 판정선의 Z (바닥 판정선보다 카메라 쪽으로 당김). 공중 노트도 같이 이동
const FIELD_WIDTH := 4.4            # 공중 Field 가로 폭 (커서 0~1에 대응)

# 진행
const LEAD_IN_MS := 3000.0          # 곡 시작 전 카운트다운 길이
const READY_MS := 1800.0            # GO 부터 첫 노트까지 적어도 이만큼 비운다
