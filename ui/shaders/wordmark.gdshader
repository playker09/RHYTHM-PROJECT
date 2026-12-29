shader_type canvas_item;
// 타이틀 글자의 색: 위쪽은 일식 빛, 아래쪽은 달그림자. mirror = 1: 물에 비친 글자(잔물결에 끊기고 아래로 사라진다).
uniform float mirror = 0.0;
uniform float height = 104.0;          // 글자 높이 (px)
uniform float width = 1280.0;
uniform float word = 656.0;            // 글자 전체의 폭 (px)
varying vec2 p;

const float SHADOW_DROP = 0.26;        // 달그림자 경계가 양 끝 글자에서 올라가는 정도 (글자 높이의 배수). 원의 가운데는 일식과 같은 세로줄 위
const float SHADOW_Y = 0.75;           // 가운데 글자에서 그림자가 시작하는 높이 (0 = 글자 위, 1 = 글자 아래)

// 글자 색. 빛은 위의 일식에서 온다: 큰 원 안쪽은 희고, 바깥은 달그림자에 잠겨 왼쪽 보라 / 오른쪽 자홍만 남는다
vec3 paint(vec2 q) {
	float x = clamp((q.x - width * 0.5) / (word * 0.887) + 0.5, 0.0, 1.0);
	vec3 side = mix(vec3(0.56, 0.50, 1.0), vec3(1.0, 0.45, 0.72), x);
	float r = word * word / (8.0 * height * SHADOW_DROP);
	float d = length(q - vec2(width * 0.5, height * SHADOW_Y - r)) - r;
	vec3 dark = side * mix(0.72, 0.34, clamp(d / (height * 0.5), 0.0, 1.0));
	return mix(dark, vec3(0.98, 0.96, 1.0), 1.0 - smoothstep(-0.7, 0.7, d));
}

float hash(vec2 q) {
	uvec2 u = uvec2(ivec2(q));
	uint h = u.x * 1597334677u ^ u.y * 3812015801u;
	h = (h ^ (h >> 15u)) * 2246822519u;
	return float((h ^ (h >> 13u)) >> 8u) / 16777215.0;
}

float noise(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	p = VERTEX;
	if (mirror > 0.5) {
		float d = 1.0 - VERTEX.y / height;                                  // 0 = 물가, 1 = 비친 글자의 끝
		VERTEX.x += (sin(VERTEX.y * 0.19 + TIME * 1.3) + sin(VERTEX.y * 0.083 - TIME * 0.9) * 1.4) * (0.4 + d * 2.6);
	}
}

void fragment() {
	vec4 c = COLOR;
	c.rgb *= paint(p);
	if (mirror > 0.5) {
		float d = 1.0 - p.y / height;
		float n = noise(vec2(p.x * 0.022 + TIME * 0.12, p.y * 0.3 + TIME * 0.7)) * 0.65 + noise(vec2(p.x * 0.05 - TIME * 0.2, p.y * 0.7 + TIME * 1.1)) * 0.35;
		c.a *= pow(1.0 - clamp(d, 0.0, 1.0), 1.6) * 0.62 * smoothstep(d * 0.62, d * 0.62 + 0.22, n + 0.12);
	}
	COLOR = c;
}
