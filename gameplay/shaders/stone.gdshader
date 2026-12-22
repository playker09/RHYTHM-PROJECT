shader_type spatial;
render_mode unshaded, cull_disabled;
// 회랑 석재. 광원은 소실점의 일식 하나(역광): 앞면은 실루엣, 길 쪽 면과 깎인 모서리만 비스듬히 빛을 받는다.
// 멀어질수록 대기색에 묻힌다. 수면 아래(water_y)의 뒤집힌 복사본은 물에 비친 모습이다.
// COLOR.r = 1 이면 빛 홈(박자에 맞춰 아래에서 빛이 오른다).
#include "res://gameplay/shaders/atmosphere.gdshaderinc"
uniform float depth = 150.0;
uniform float water_y = -10.0;
uniform float pulse = 0.0;
uniform float calm = 0.0;               // 1 = 플레이 중: 돌에 걸린 빛을 줄여 노트가 먼저 보이게
uniform vec2 flash = vec2(0.0);        // 연출 발광 (왼쪽, 오른쪽)
uniform vec3 rim_left : source_color = vec3(0.56, 0.48, 1.0);
uniform vec3 rim_right : source_color = vec3(1.0, 0.31, 0.62);
varying vec3 wp;
varying vec3 wn;
varying vec3 lp;
varying vec3 seen;                     // 휘어진 뒤 실제로 보이는 위치

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = mat3(MODEL_MATRIX) * NORMAL;
	lp = VERTEX;
	seen = lens(wp, CAMERA_POSITION_WORLD);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(seen, 1.0);
}

void fragment() {
	vec3 p = wp;
	vec3 n = normalize(wn);
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 view_dir = normalize(seen - cam);    // 화면에 보이는 방향 (대기색용)
	if (p.y < water_y) {                   // 물에 비친 쪽은 되접어서 계산
		p.y = 2.0 * water_y - p.y;
		cam.y = 2.0 * water_y - cam.y;
		n.y = -n.y;
	}
	vec3 v = normalize(cam - p);
	float d = length(p - cam);
	float right = step(0.0, p.x);
	vec3 rim = mix(rim_left, rim_right, right);
	float fl = mix(flash.x, flash.y, right);
	vec3 tone = atmo_tone(view_dir);

	// 돌 쌓은 층: 층마다 거칠기가 조금씩 다르고 이음매가 어둡다
	float course = lp.y / 1.6;
	float cid = floor(course);
	float cw = fwidth(course);
	float joint = (1.0 - smoothstep(0.012, 0.02 + cw, abs(fract(course) - 0.5) * -1.0 + 0.5)) * (1.0 - smoothstep(0.1, 0.35, cw));
	vec2 suv = vec2(lp.x + lp.z, lp.y);
	float grain = noise2(suv * 2.3) * 0.6 + noise2(suv * 7.0) * 0.4;
	float rough = 0.72 + hash2(vec2(cid, 3.0)) * 0.3 + (grain - 0.5) * 0.5 * (1.0 - smoothstep(20.0, 60.0, d));

	// 역광: 뒤쪽 면의 직접광 + 비스듬한 면의 넓은 반사
	float back = max(dot(n, normalize(vec3(0.0, 0.15, -1.0))), 0.0);
	vec3 r = reflect(-v, n);
	float ang = acos(clamp(-r.z, -1.0, 1.0));
	float fres = 0.12 + 0.88 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0);
	float sheen = exp(-ang * 2.8) * fres;
	vec3 hot = mix(tone, vec3(1.0, 0.92, 1.0), 0.4);
	vec3 c = tone * 0.006;
	c += tone * back * 0.06;
	c += hot * sheen * rough * (0.95 + pulse * 0.15);

	// 하이웨이에서 새어 나온 빛이 아래쪽을 물들인다
	vec3 to_road = vec3(-p.x, 0.4 - p.y, 0.0);
	float rd = length(to_road);
	float bounce = (max(dot(n, to_road / rd), 0.0) + 0.12) * exp(-rd * 0.16);
	c += rim * bounce * rough * (0.13 + fl * 0.9);
	c *= (1.0 - joint * 0.55) * (1.0 - calm * 0.45);

	// 빛 홈
	float h = (p.y + 5.0) / 14.0;
	float rise = exp(-abs(h - (1.0 - pulse) * 1.1) * 6.0) * pulse;
	c = mix(c, mix(rim, vec3(1.0), 0.25) * ((0.1 + rise * 0.3) * smoothstep(8.0, 34.0, d) * (1.0 - calm * 0.6) + fl * 1.6), COLOR.r);

	// 대기 원근
	float fog = 1.0 - exp(-d * d / 5200.0);
	fog = max(fog, smoothstep(depth * 0.7, depth * 0.95, -wp.z));
	ALBEDO = mix(c, atmosphere(view_dir, pulse), fog);
}
