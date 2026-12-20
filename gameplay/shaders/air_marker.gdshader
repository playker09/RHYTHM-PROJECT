shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled;
// 스카이 도착 지점 마커 (아르케아 식 보석 마름모): 항상 카메라를 본다.
// 면 4개를 밝기만 다르게 칠해 깎인 보석처럼 보이게 하고, 가는 밝은 테두리 + 옅은 번짐.
uniform vec3 color : source_color = vec3(1.0);
uniform float level = 1.0;        // 떠 있는 정도 0~1 (투명도)
uniform float approach = 0.0;     // 다가온 정도 0~1 (도착 직전에 조금 밝아진다)

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	p.y = -p.y;                                   // 위 = +
	float dia = abs(p.x) + abs(p.y) * 0.8;        // 세로가 조금 긴 마름모
	float fw = fwidth(dia) * 1.2;
	const float R = 0.62;
	float body = 1.0 - smoothstep(R - fw, R + fw, dia);
	// 면: 왼쪽 위 밝음, 오른쪽 위 중간, 왼쪽 아래 중간, 오른쪽 아래 어두움
	float shade = p.y > 0.0 ? (p.x < 0.0 ? 1.0 : 0.72) : (p.x < 0.0 ? 0.6 : 0.42);
	// 면 사이 능선 (가로/세로 가는 밝은 선)
	float ridge = (1.0 - smoothstep(0.0, 0.035, abs(p.x))) + (1.0 - smoothstep(0.0, 0.035, abs(p.y)));
	float edge = 1.0 - smoothstep(0.0, 0.05 + fw, abs(dia - R + 0.03));
	float halo = max(exp(-dia * 3.6) - 0.012, 0.0) * 0.35;
	float glow = 1.0 + approach * 0.2;
	vec3 c = color * shade;
	c = mix(c, vec3(1.0), clamp(ridge * 0.35 + edge * 0.75, 0.0, 1.0) * body);
	ALBEDO = c * glow;
	ALPHA = clamp(body * 0.92 + edge * body + halo, 0.0, 1.0) * level;
}
