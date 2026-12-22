shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled;
// 튜토리얼: 커서 옆에서 움직일 쪽으로 천천히 흘러가는 가는 꺾쇠. dir 의 부호 = 쪽, 크기 = 진하기.
uniform vec2 size = vec2(3.0, 0.5);
uniform vec3 color : source_color = vec3(1.0, 0.78, 0.12);
uniform float dir = 0.0;
uniform float level = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * size;
	p.x *= sign(dir);
	float fw = fwidth(p.x) * 1.2;
	float flow = fract(TIME * 0.7);
	float a = 0.0;
	for (int i = 0; i < 3; i++) {
		float u = (float(i) + flow) / 3.0;
		float d = abs(p.x - mix(0.42, 1.3, u) + abs(p.y)) * 0.707;      // 앞(+x)이 뾰족한 꺾쇠
		float arm = 1.0 - smoothstep(0.16, 0.16 + fw, abs(p.y));
		a = max(a, (1.0 - smoothstep(0.022, 0.022 + fw, d)) * arm * sin(u * PI));
	}
	ALBEDO = color * 1.5;
	ALPHA = a * abs(dir) * level;
}
