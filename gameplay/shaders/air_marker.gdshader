shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled;
// 스카이 롱노트가 시작할 자리: 작은 일식. 검은 원반 + 오른쪽 위에서 새는 빛 + Field 색 코로나.
// 둘레의 가는 호가 한 바퀴 돌아 닫히는 순간이 노트가 닿는 때다 (결과/일시정지의 호 + 마름모와 같은 말). 항상 카메라를 본다.
uniform vec3 color : source_color = vec3(1.0);
uniform float level = 1.0;        // 떠 있는 정도 0~1 (투명도)
uniform float approach = 0.0;     // 다가온 정도 0~1 (호가 닫힌 정도)

const vec3 INK = vec3(0.004, 0.003, 0.010);
const vec2 SUN = vec2(0.62, 0.785);   // 빛이 새는 쪽
const float DISC = 0.33;              // 원반과 호의 반지름 (사각형 반폭 = 1)
const float RING = 0.58;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

// 가장자리가 고른 채움과 선. px = 화면 1픽셀의 크기
float inside(float d, float px) {
	return 1.0 - smoothstep(-px * 0.5, px * 0.5, d);
}
float line(float d, float px, float half_px) {
	return inside(abs(d) - half_px * px, px);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	p.y = -p.y;                                   // 위 = +
	float px = length(vec2(dFdx(p.x), dFdy(p.x)));
	float r = length(p);
	float lit = pow(0.5 + 0.5 * dot(p / max(r, 0.001), SUN), 3.0);
	vec3 white = mix(color, vec3(1.0), 0.78);

	// 뒤에 깔리는 그늘: 밝은 롱노트 위에서도 호와 원반이 읽히게
	float a = inside(r - RING, 0.1) * 0.5;
	vec3 col = INK;
	// 코로나
	float corona = exp(-max(r - DISC, 0.0) * 9.0) * (0.35 + 0.55 * lit) * (1.0 - smoothstep(0.7, 1.0, r));
	col = mix(col, color, corona);
	a = max(a, corona);
	// 원반과 테두리 (빛이 새는 쪽이 초승달처럼 두껍다)
	float disc = inside(r - DISC, px);
	float sun = inside(length(p - SUN * 0.034) - (DISC + 0.022), px) * (1.0 - disc);
	float rim = max(sun, line(r - DISC - px, px, 0.7) * 0.75);
	col = mix(mix(col, INK, disc), white * (1.0 + 0.5 * lit), rim);
	a = max(a, max(disc, rim));
	// 시계 방향으로 닫히는 호 + 끝의 마름모
	float done = min(approach / 0.94, 1.0) * TAU;
	float ang = atan(p.x, p.y);
	ang += ang < 0.0 ? TAU : 0.0;
	vec2 tip = abs(p - vec2(sin(done), cos(done)) * RING);
	float mark = max(line(r - RING, px, 1.0) * step(ang, done), inside(tip.x + tip.y - 0.075, px * 1.4));
	mark = max(mark, line(r - RING, px, 0.6) * 0.28);
	col = mix(col, white, mark);
	a = max(a, mark);

	ALBEDO = col;
	ALPHA = a * level;
}
