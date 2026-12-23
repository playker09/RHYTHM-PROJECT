// 회랑 아래의 검은 수면. 거의 거울처럼 잔잔하다: 아래에 놓인 뒤집힌 구조물을 비추고, 일식 빛이 물결에 부서져 길게 내려온다.
// abyss.gdshader(메뉴/결과: 화면을 읽어 비친 모습이 일렁인다)와 abyss_play.gdshader(플레이: 겹쳐 그리기만 해서 가볍다)가 같이 쓰는 본문.
// WOBBLE 이 정의돼 있으면 screen_tex 로 비친 모습을 흔든다.
#include "res://gameplay/shaders/atmosphere.gdshaderinc"
uniform sampler2D ripple : repeat_enable, filter_linear_mipmap_anisotropic;      // tools/gen_water.py: RG 기울기
uniform float scroll = 0.0;            // 0~64 로 되풀이 (물결 한 장의 크기는 64의 약수)
uniform float pulse = 0.0;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 slope(vec2 p, float size, vec2 drift_dir) {
	return texture(ripple, p / size + drift_dir * drift).xy * 2.0 - 1.0;
}

void fragment() {
	vec2 q = vec2(wp.x, wp.z - scroll);
	vec3 rel = wp - CAMERA_POSITION_WORLD;
	float dist = length(rel);
	vec3 view_dir = rel / dist;

	// 물결: 큰 너울 + 잔물결. 멀리서는 밉맵이 저절로 잔잔하게 만든다
	vec2 g = slope(q, 32.0, vec2(0.003, 0.011)) * 0.5 + slope(q, 16.0, vec2(-0.008, 0.017)) * 0.35 + slope(q.yx, 8.0, vec2(0.021, -0.012)).yx * 0.2;

	float grazing = pow(1.0 - abs(view_dir.y), 4.0);
	float mirror = mix(0.3, 0.92, grazing);      // 비친 모습이 남는 정도
#ifdef WOBBLE
	// 거울: 물결의 앞뒤 기울기는 비친 모습을 세로로, 좌우 기울기는 가로로 흔든다
	float near = exp(-dist * 0.012);
	vec2 off = vec2(g.x * 0.006, g.y * 0.03) * near;
	off *= smoothstep(0.0, 0.05, 1.0 - SCREEN_UV.y);      // 화면 밖은 비출 것이 없다
	vec3 refl = textureLod(screen_tex, SCREEN_UV + off, 0.0).rgb;
	vec3 c = refl * mirror;
#else
	vec3 c = vec3(0.0);                          // 비친 모습은 이미 그려진 뒤집힌 구조물이 그대로 비쳐 보인다 (ALPHA)
#endif

	// 물에 부서진 일식 빛: 물결마다 반사 방향이 달라, 일식 아래로 가늘고 길게 끊어진 빛길이 생긴다
	vec3 n = normalize(vec3(g.x * 0.16, 1.0, g.y * 0.34));
	vec3 r = reflect(view_dir, n);
	r.y = abs(r.y);
	float a = max(eclipse_angle(normalize(r)) - ECLIPSE_R * 0.45, 0.0);
	float road = exp(-pow(abs(view_dir.x) / 0.115, 2.0));                   // 기둥 사이로 들어온 빛만 물에 닿는다
	float fres = 0.1 + 0.9 * grazing;
	vec3 tone = atmo_tone(view_dir);
	vec3 pale = mix(tone, vec3(1.0, 0.94, 1.0), 0.45);
	float slick = exp(-a * 9.0);
	float spark = pow(slick, 5.0);
	c += (tone * slick * 0.045 + pale * spark * (0.42 + pulse * 0.04)) * road * fres;

	// 수평선에서 하늘과 이어지고, 일식 둘레는 물결로 흔들지 않는다
	float ea = eclipse_angle(view_dir);
	float sky = max(smoothstep(110.0, 300.0, dist), 1.0 - smoothstep(ECLIPSE_R * 1.05, ECLIPSE_R * 1.9, ea));
	if (sky > 0.0) {
		c = mix(c, atmosphere(view_dir, pulse, sky), sky);
	}
	ALBEDO = dither(c, FRAGCOORD.xy);
#ifndef WOBBLE
	ALPHA = 1.0 - mirror * (1.0 - sky);          // 미리 곱한 알파: 결과 = c + 뒤의 화면 * (1 - ALPHA)
#endif
}
