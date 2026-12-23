// 무대 하늘: 잉크색 공허 + 성운 + 별 + 소실점의 일식(검은 원반과 코로나). 박자에 맞춰 코로나가 뛴다.
// sky.gdshader(메뉴/결과)와 sky_play.gdshader(플레이)가 같이 쓰는 본문. NEBULA 가 정의돼 있으면 성운을 그린다.
#include "res://gameplay/shaders/atmosphere.gdshaderinc"
uniform float pulse = 0.0;
uniform float energy = 1.0;            // 전체 밝기 (메뉴에서 낮춘다)

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

#ifdef NEBULA
float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash3(i), hash3(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y),
		f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += noise3(p) * a;
		p = p * 2.03 + vec3(1.7, 9.2, 4.1);
		a *= 0.5;
	}
	return v;
}

#endif

float stars(vec3 dir, float scale, float cut) {
	vec3 g = floor(dir * scale);
	float h = hash3(g);
	if (h < cut) {
		return 0.0;
	}
	float tw = 0.55 + 0.45 * sin(TIME * (0.8 + h * 4.0) + h * 80.0);
	float m = smoothstep(0.34, 0.05, length(fract(dir * scale) - 0.5));
	return tw * m * fract(h * 311.0);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
#ifdef NEBULA
	if (AT_QUARTER_RES_PASS) {
		// 성운: 옅고 흐릿한 무늬라 가로세로 1/4 크기로 따로 그려 늘려 쓴다 (제일 무거운 노이즈)
		float n = fbm(dir * 2.6 + vec3(0.0, TIME * 0.006, 0.0));
		float n2 = fbm(dir * 5.5 - vec3(TIME * 0.004, 0.0, 3.0));
		COLOR = vec3(smoothstep(0.42, 0.85, n) * (0.4 + n2));
	} else {
#endif
	float a = eclipse_angle(dir);
	vec3 tone = atmo_tone(dir);

	// 바탕 + 일식에서 번지는 빛 (구조물이 묻히는 색과 같은 함수)
	vec3 c = atmosphere(dir);

	float clear_sky = smoothstep(ECLIPSE_R * 1.1, ECLIPSE_R * 2.6, a);     // 일식 안과 둘레에는 별/성운을 그리지 않는다

#ifdef NEBULA
	// 성운
	float cloud = QUARTER_RES_COLOR.r;
	c += tone * cloud * 0.028 * exp(-abs(dir.y) * 1.6) * clear_sky;
#endif

	// 별 (두 겹)
	float below = smoothstep(-0.12, 0.05, dir.y);
	c += vec3(0.8, 0.85, 1.0) * (stars(dir, 140.0, 0.9955) * 0.5 + stars(dir, 70.0, 0.997) * 0.9) * below * clear_sky;

	// 멀리 있는 큰 고리
	c += tone * (exp(-abs(a - (0.36 + pulse * 0.01)) * 300.0) * (0.03 + pulse * 0.07) + exp(-abs(a - 0.6) * 420.0) * 0.014);

	COLOR = dither(c * energy, FRAGCOORD.xy);
#ifdef NEBULA
	}
#endif
}
