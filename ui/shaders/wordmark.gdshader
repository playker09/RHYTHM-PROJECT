shader_type canvas_item;
// 타이틀 글자에 얹는 빛. mirror = 0: 달그림자가 글자 위를 아주 천천히 지나간다. mirror = 1: 물에 비친 글자(잔물결에 끊기고 아래로 사라진다).
uniform float mirror = 0.0;
uniform float height = 104.0;          // 글자 높이 (px)
uniform float width = 1280.0;
varying vec2 p;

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
	if (mirror > 0.5) {
		float d = 1.0 - p.y / height;
		float n = noise(vec2(p.x * 0.022 + TIME * 0.12, p.y * 0.3 + TIME * 0.7)) * 0.65 + noise(vec2(p.x * 0.05 - TIME * 0.2, p.y * 0.7 + TIME * 1.1)) * 0.35;
		c.a *= pow(1.0 - clamp(d, 0.0, 1.0), 1.6) * 0.62 * smoothstep(d * 0.62, d * 0.62 + 0.22, n + 0.12);
	} else {
		float x = p.x / width + (p.y / height - 0.5) * 0.05;
		float at = fract(TIME / 19.0) * 1.9 - 0.45;
		c.rgb *= 1.0 - 0.5 * exp(-pow((x - at) / 0.13, 2.0));
	}
	COLOR = c;
}
