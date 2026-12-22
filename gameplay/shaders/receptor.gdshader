shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// 키 패드: 레인이 카메라 쪽으로 이어진 검은 금속 판. 판정선 쪽 가장자리에만 빛이 얇게 걸리고, 누르면 그쪽부터 빛이 차오른다.
// 튜토리얼에서는 테두리에 노란 가는 선이 켜지고(focus), 눌러야 할 키만 노트가 다가올수록 밝아진다(cue).
uniform vec2 size = vec2(1.1, 0.84);
uniform vec2 body = vec2(0.98, 0.6);
uniform vec3 color : source_color = vec3(0.6, 0.64, 1.0);
uniform vec3 hot : source_color = vec3(0.6, 0.94, 1.0);
uniform vec3 guide : source_color = vec3(1.0, 0.8, 0.2);
uniform float press = 0.0;
uniform float focus = 0.0;
uniform float cue = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * size;
	vec2 q = abs(p) - body * 0.5;
	vec2 fw = fwidth(p) * 1.2;
	float inside = (1.0 - smoothstep(-fw.x, fw.x, q.x)) * (1.0 - smoothstep(-fw.y, fw.y, q.y));
	float v = clamp((p.y + body.y * 0.5) / body.y, 0.0, 1.0);          // 0 = 판정선 쪽, 1 = 카메라 쪽
	float top = 1.0 - smoothstep(0.014, 0.014 + fw.y, p.y + body.y * 0.5);
	float side = 1.0 - smoothstep(0.009, 0.009 + fw.x, -q.x);
	float bottom = 1.0 - smoothstep(0.014, 0.014 + fw.y, -q.y);
	float line = max(top, side * 0.55 * (1.0 - smoothstep(0.0, 0.7, v)));

	// 판: 거의 검고, 판정선 쪽에서 들어온 빛이 비스듬히 스러진다
	vec3 c = vec3(0.007, 0.006, 0.014) + color * (0.16 * exp(-v * 4.0) + line * 0.5);
	// 누름: 판정선 쪽부터 차오르는 빛
	c = mix(c, hot * (0.09 + 0.95 * exp(-v * 2.6) + line * 0.9), press);
	// 튜토리얼 강조
	float frame = max(max(top, side), bottom);
	float g = focus * (1.0 - press * 0.75);
	c = mix(c, guide * mix(0.42, 1.25, cue), frame * g);
	c += guide * g * cue * 0.34 * exp(-v * 1.6);

	ALBEDO = c;
	ALPHA = inside * mix(0.86, 0.95, press);
}
