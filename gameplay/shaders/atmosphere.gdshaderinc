// 무대 공통 대기: 일식에서 번지는 빛 + 지평선 안개. 하늘과 구조물(먼 곳)이 같은 함수를 써서 이음매 없이 묻힌다.
const float ECLIPSE_R = 0.1;           // 일식 반지름 (라디안)
uniform float lift = 0.0;              // 일식을 지평선(소실점)에서 이만큼 올린다 (라디안). 무대와 길이 같은 값을 써야 한다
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

float atmo_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float atmo_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(atmo_hash(i), atmo_hash(i + vec2(1.0, 0.0)), f.x), mix(atmo_hash(i + vec2(0.0, 1.0)), atmo_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// 길이 일식 테두리에서 끝나게 하는 마스크. 원반 안 = 0
float rim_mask(vec3 p, vec3 cam) {
	float a = eclipse_angle(normalize(p - cam));
	return smoothstep(ECLIPSE_R * 0.99, ECLIPSE_R * 1.12, a);
}

vec3 atmo_tone(vec3 dir) {
	return mix(TONE_L, TONE_R, clamp(dir.x * 1.6 + 0.5, 0.0, 1.0));
}

// 별/성운을 뺀 하늘색
vec3 atmosphere(vec3 dir, float pulse) {
	float a = eclipse_angle(dir);
	vec3 tone = atmo_tone(dir);
	float out_d = max(a - ECLIPSE_R, 0.0);
	float front = smoothstep(-0.3, 0.6, -dir.z);
	vec3 c = mix(vec3(0.0012, 0.001, 0.004), vec3(0.006, 0.004, 0.018), exp(-abs(dir.y) * 3.0));
	float low = mix(0.35, 1.0, smoothstep(-0.13, 0.03, dir.y));                      // 길과 노트가 지나는 아래쪽은 어둡게
	c += tone * exp(-out_d * 5.5) * (0.06 + pulse * 0.012) * low;
	c += tone * exp(-abs(dir.y) * 7.0) * 0.022 * front;                              // 지평선 안개
	c += mix(tone, vec3(1.0, 0.9, 1.0), 0.35) * exp(-out_d * 15.0) * 0.07 * low;            // 원반 둘레의 짙은 빛
	// 코로나와 흰 테두리: 먼 구조물이 묻힌 자리에도 끊기지 않게 여기서 그린다
	vec3 hot = mix(tone, vec3(1.0, 0.94, 1.0), 0.6);
	// 빛살: 각도를 원 위의 점으로 넣어 이음매가 없다
	vec2 ray = dir.xy - eclipse_dir().xy * dot(dir, eclipse_dir());
	ray /= max(length(ray), 0.00001);
	float rays = 0.45 * atmo_noise(ray * 3.0 + vec2(11.3, 5.6)) + 0.3 * atmo_noise(ray * 9.0 + vec2(37.2, 23.4));
	c += mix(tone, hot, 0.5) * exp(-out_d * (26.0 - pulse * 6.0)) * (0.24 + pulse * 0.14) * low * (0.7 + rays * 1.1);
	c += hot * exp(-abs(a - ECLIPSE_R) * 420.0) * (1.5 + pulse * 0.6) * mix(0.5, 1.0, low);
	float inside = 1.0 - smoothstep(ECLIPSE_R - 0.004, ECLIPSE_R, a);
	vec3 disc = tone * 0.012 * smoothstep(ECLIPSE_R * 0.4, ECLIPSE_R, a) + hot * exp(-abs(a - ECLIPSE_R) * 420.0) * 1.2 * smoothstep(ECLIPSE_R - 0.012, ECLIPSE_R, a);
	return mix(c, disc, inside);
}
