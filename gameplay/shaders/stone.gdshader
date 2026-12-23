shader_type spatial;
render_mode unshaded, cull_back;
// 회랑 석재. 광원은 소실점의 일식 하나(역광): 앞면은 실루엣, 길 쪽 면과 깎인 모서리만 비스듬히 빛을 받는다.
// 멀어질수록 대기색에 묻힌다. 수면 아래(water_y)의 뒤집힌 복사본은 물에 비친 모습이다.
// 돌은 거의 무채색이고 색은 빛과 안개에만 있다. COLOR.r = 1 은 기둥의 세로 홈: 평소에는 어둡게 파인 자리, 채보 연출(flash) 때만 빛난다.
#include "res://gameplay/shaders/atmosphere.gdshaderinc"
uniform sampler2D surface : repeat_enable, filter_linear_mipmap_anisotropic;   // tools/gen_stone.py: RG 노멀, B 얼룩, A 파인 곳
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
varying vec3 ln;
varying vec3 seen;                     // 휘어진 뒤 실제로 보이는 위치

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = mat3(MODEL_MATRIX) * NORMAL;
	lp = VERTEX;
	ln = NORMAL;
	seen = lens(wp, CAMERA_POSITION_WORLD);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(seen, 1.0);
}

// atmo_hash 와 같은 값을 표에서 읽는다 (0 이상 255 이하 정수 좌표)
float stone_hash(vec2 p) {
	return texelFetch(lattice, ivec2(p), 0).r;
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

	// 표면: 세 방향에서 입힌 돌결. 거친 노멀이 모서리와 면의 빛을 고르지 않게 깨뜨린다
	vec3 w = pow(abs(ln), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 q = lp * 0.19;
	q.x += step(0.0, lp.x) * 0.37;
	// 이 면에 거의 쓰이지 않는 방향은 읽지 않는다 (ln 은 면마다 하나라 픽셀 사이에 갈리지 않는다)
	vec4 sx = w.x > 0.004 ? texture(surface, q.zy) : vec4(0.5, 0.5, 0.5, 1.0);
	vec4 sy = w.y > 0.004 ? texture(surface, q.xz) : vec4(0.5, 0.5, 0.5, 1.0);
	vec4 sz = w.z > 0.004 ? texture(surface, q.xy) : vec4(0.5, 0.5, 0.5, 1.0);
	vec2 tx = sx.xy * 2.0 - 1.0;
	vec2 ty = sy.xy * 2.0 - 1.0;
	vec2 tz = sz.xy * 2.0 - 1.0;
	float near = 1.0 - smoothstep(18.0, 70.0, d);
	vec3 bump = vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z;
	float stain = dot(vec3(sx.z, sy.z, sz.z), w);
	float cavity = dot(vec3(sx.a, sy.a, sz.a), w);

	// 쌓은 돌: 층마다 어긋난 세로 이음매, 덩이마다 다른 밝기, 이음매 아래 모서리가 닳아 빛을 받는다
	float side_u = dot(lp, normalize(cross(vec3(0.0, 1.0, 0.0), vec3(ln.x, 0.0, ln.z) + vec3(0.0001, 0.0, 0.0))));
	float ragged = (stain - 0.5) * 0.16;
	float course = lp.y / 1.6 + ragged * 0.25;
	float cid = floor(course);
	float brick = side_u / 1.9 + stone_hash(vec2(mod(cid, 31.0), 5.0)) + ragged * 0.2;
	float bid = floor(brick);
	float upright = 1.0 - abs(ln.y);
	float wy = fwidth(course) * 1.6;
	float wx = fwidth(side_u / 1.9) * 1.2;
	float fy = fract(course);
	float jy = (1.0 - smoothstep(0.014, 0.022 + wy, min(fy, 1.0 - fy))) * (1.0 - smoothstep(0.1, 0.35, wy));
	float jx = (1.0 - smoothstep(0.01, 0.017 + wx, abs(fract(brick) - 0.5) * -1.0 + 0.5)) * (1.0 - smoothstep(0.1, 0.35, wx));
	float joint = max(jy, jx * 0.8) * upright;
	float worn = smoothstep(0.86, 0.985, fy) * (1.0 - jy) * upright * near;
	float block = 0.78 + 0.44 * stone_hash(vec2(mod(cid, 31.0), mod(bid, 17.0) + 3.0));
	float albedo = block * mix(0.55, 1.35, smoothstep(0.2, 0.8, stain)) * cavity;

	n = normalize(n + bump * mix(0.2, 0.6, near) * vec3(1.0, p.y == wp.y ? 1.0 : -1.0, 1.0) + vec3(0.0, worn * 0.35, 0.0));

	// 역광: 뒤쪽 면의 직접광 + 비스듬한 면의 넓은 반사. 돌은 색을 거의 띠지 않는다
	vec3 light = mix(tone, vec3(0.8, 0.76, 0.92), 0.5);
	vec3 pale = mix(tone, vec3(0.92, 0.88, 1.0), 0.72);
	float back = max(dot(n, normalize(vec3(0.0, 0.15, -1.0))), 0.0);
	vec3 r = reflect(-v, n);
	float ang = acos(clamp(-r.z, -1.0, 1.0));
	float fres = 0.1 + 0.9 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0);
	float sheen = exp(-ang * 2.6) * fres;
	// 길 쪽을 보는 면은 회랑 안에 퍼진 빛을 옅게 받는다: 아래로 갈수록, 아치 그늘일수록 어둡다
	float inward = clamp(-n.x * sign(p.x) * 0.6 + 0.4, 0.0, 1.0);
	float height = smoothstep(-10.0, 9.0, p.y) * (1.0 - smoothstep(9.0, 22.0, p.y) * 0.5);
	vec3 c = light * inward * height * 0.012 * exp(-d * 0.012);
	c += light * back * 0.05;
	c += pale * sheen * (0.8 + pulse * 0.1);

	// 하이웨이에서 새어 나온 빛이 아래쪽을 물들인다
	vec3 to_road = vec3(-p.x, 0.4 - p.y, 0.0);
	float rd = length(to_road);
	float bounce = (max(dot(n, to_road / rd), 0.0) + 0.12) * exp(-rd * 0.16);
	c += rim * bounce * (0.05 + fl * 0.9);
	c *= albedo * (1.0 - joint * 0.8) * (1.0 - calm * 0.58);

	// 세로 홈: 어둡게 파인 자리. 연출 때만 빛이 오른다
	c = mix(c, c * 0.25 + mix(rim, vec3(1.0), 0.25) * fl * 1.6, COLOR.r);

	// 대기 원근
	float fog = 1.0 - exp(-d * d / 5200.0);
	fog = max(fog, smoothstep(depth * 0.7, depth * 0.95, -wp.z));
	ALBEDO = dither(mix(c, atmosphere(view_dir), fog), FRAGCOORD.xy);
}
