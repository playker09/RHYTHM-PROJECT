// 무대 공통 대기: 일식에서 번지는 빛 + 지평선 안개. 하늘과 구조물(먼 곳)이 같은 함수를 써서 이음매 없이 묻힌다.
const float ECLIPSE_R = 0.1;           // 일식 반지름 (라디안)
uniform float lift = 0.0;              // 일식을 지평선(소실점)에서 이만큼 올린다 (라디안). 무대와 길이 같은 값을 써야 한다
uniform vec2 bead = vec2(0.58, 0.815);  // 테두리에서 햇빛이 새어 나오는 점의 방향. Stage 가 천천히 움직인다
uniform float drift = 0.0;              // 흐른 시간 (초). 빛살이 천천히 일렁인다
uniform float reveal = 0.0;             // 결과 화면: 달이 비켜나며 해가 드러난 정도 0~1. 빛도 밤에서 새벽으로 바뀐다
// atmo_hash 를 미리 계산해 둔 표 (Lattice.texture()). 픽셀마다 난수를 다시 계산하지 않으려고 쓴다. 이 파일을 쓰는 머티리얼은 꼭 넣어야 한다
uniform sampler2D lattice : repeat_enable, filter_nearest;
const float LATTICE_SIZE = 256.0;       // Lattice.SIZE 와 같은 값
const vec3 TONE_L = vec3(0.145, 0.089, 1.0);
const vec3 TONE_R = vec3(1.0, 0.055, 0.296);

vec3 eclipse_dir() {
	return normalize(vec3(0.0, lift, -1.0));
}

// 일식 중심에서 벌어진 각도
float eclipse_angle(vec3 dir) {
	return acos(clamp(dot(dir, eclipse_dir()), -1.0, 1.0));
}

// 일식 둘레로 휘는 공간: 먼 구조물이 원반과 겹치지 않고 테두리 바깥으로 비켜 둘러싼다. 가까운 것은 그대로다.
vec3 lens(vec3 p, vec3 cam) {
	vec3 r = p - cam;
	float d = max(length(r), 0.001);
	vec3 u = r / d;
	vec3 f = eclipse_dir();
	float a = eclipse_angle(u);
	float w = smoothstep(22.0, 75.0, d) * (1.0 - smoothstep(0.5, 1.2, a));
	float e = ECLIPSE_R * 1.16;
	float a2 = sqrt(a * a + e * e * w);
	vec3 side = u - f * dot(u, f);
	return cam + d * (side / max(length(side), 0.00001) * sin(a2) + f * cos(a2));
}

// 정수 좌표용 난수. sin 을 쓰는 흔한 방식은 이웃 칸에서 같은 점을 계산해도 반올림이 달라 빛살에 칼로 자른 듯한 경계가 생긴다
float atmo_hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + 0.5)));
	uint h = q.x * 1597334677u ^ q.y * 3812015801u;
	h = (h ^ (h >> 15u)) * 2246822519u;
	h = (h ^ (h >> 13u)) * 3266489917u;
	return float((h ^ (h >> 16u)) >> 8u) / 16777215.0;
}

float atmo_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = textureGather(lattice, (i + 1.0) / LATTICE_SIZE);      // 네 모서리를 한 번에: x (0,1), y (1,1), z (1,0), w (0,0)
	return mix(mix(h.w, h.z, f.x), mix(h.x, h.y, f.x), f.y);
}

// Mobile 렌더러의 3D 화면은 색마다 10비트(0~2)라 어두운 그라데이션에 띠가 생긴다. 한 칸 크기의 고정된 노이즈로 경계를 흩는다
vec3 dither(vec3 c, vec2 px) {
	float n = fract(52.9829189 * fract(dot(floor(px), vec2(0.06711056, 0.00583715))));
	return max(c + (vec3(n, fract(n + 0.33), fract(n + 0.67)) - 0.5) * (2.0 / 1023.0), vec3(0.0));
}

// 길이 일식 테두리에서 끝나게 하는 마스크. 원반 안 = 0
float rim_mask(vec3 p, vec3 cam) {
	float a = eclipse_angle(normalize(p - cam));
	return smoothstep(ECLIPSE_R * 0.99, ECLIPSE_R * 1.12, a);
}

vec3 atmo_tone(vec3 dir) {
	float x = clamp(dir.x * 1.6 + 0.5, 0.0, 1.0);
	return mix(mix(TONE_L, TONE_R, x), mix(vec3(0.42, 0.13, 0.62), vec3(1.0, 0.33, 0.13), x), reveal * 0.85);
}

// --- 대기 지도: 하늘색은 방향 하나로 정해지므로 atmosphere_map.gdshader 가 프레임마다 한 번만 그려 두고, 하늘/구조물/수면은 읽기만 한다 ---
// 가로 = 일식 둘레를 도는 각도, 세로 = 테두리에서 벌어진 정도(제곱근: 테두리 근처가 촘촘하다)
uniform sampler2D atmo_map : repeat_enable, filter_linear;
const float MAP_ROWS = 256.0;          // Stage.MAP_SIZE.y 와 같은 값
const float MAP_SPAN = 3.05;           // 지도가 담는 각도 (라디안, 테두리부터)

// 원 위의 방향. 각도 대신 써서 이음매가 없다
vec2 atmo_ray(vec3 dir) {
	vec2 ray = dir.xy - eclipse_dir().xy * dot(dir, eclipse_dir());
	return ray / max(length(ray), 0.00001);
}

// 햇빛이 새는 점(bead) 쪽이 밝고 반대쪽은 어둡다
float atmo_lit(vec2 ray) {
	return mix(0.3, 1.0, pow(clamp(dot(ray, bead) * 0.5 + 0.5, 0.0, 1.0), 1.6));
}

// 별/성운을 뺀 하늘색
vec3 atmosphere(vec3 dir) {
	float a = eclipse_angle(dir);
	vec2 ray = atmo_ray(dir);
	vec3 disc = vec3(0.0);
	if (a < ECLIPSE_R) {
		// 원반: 가장자리 안쪽에 비치는 아주 옅은 빛으로 평평한 구멍이 아니라 둥근 천체로 보이게 한다
		disc = atmo_tone(dir) * (0.004 + 0.05 * pow(a / ECLIPSE_R, 9.0)) * atmo_lit(ray);
		if (a <= ECLIPSE_R - 0.0012) {
			return disc;
		}
	}
	float v = sqrt(clamp((a - ECLIPSE_R) / MAP_SPAN, 0.0, 1.0));
	vec2 uv = vec2(atan(ray.y, ray.x) / TAU, (v * (MAP_ROWS - 1.0) + 0.5) / MAP_ROWS);
	return mix(disc, textureLod(atmo_map, uv, 0.0).rgb, smoothstep(ECLIPSE_R - 0.0012, ECLIPSE_R, a));
}
