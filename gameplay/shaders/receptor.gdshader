shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// 키 패드: 레인이 카메라 쪽으로 이어진 면. 위쪽 가는 선과 아래로 가라앉는 바탕뿐이고, 누르면 판정선 쪽부터 빛이 차오른다.
uniform vec2 size = vec2(1.1, 0.84);
uniform vec2 body = vec2(0.98, 0.6);
uniform vec3 color : source_color = vec3(0.6, 0.64, 1.0);
uniform vec3 hot : source_color = vec3(0.6, 0.94, 1.0);
uniform float press = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * size;
	vec2 q = abs(p) - body * 0.5;
	float fw = fwidth(p.x) * 1.2;
	float inside = (1.0 - smoothstep(-fw, fw, q.x)) * (1.0 - smoothstep(-fw, fw, q.y));
	float v = clamp((p.y + body.y * 0.5) / body.y, 0.0, 1.0);          // 0 = 판정선 쪽, 1 = 카메라 쪽
	float bar = 1.0 - smoothstep(0.018, 0.018 + fw, p.y + body.y * 0.5);
	float corner = 1.0 - smoothstep(0.012, 0.012 + fw, -q.x);          // 양옆 짧은 세로선
	corner *= 1.0 - smoothstep(0.0, 0.45, v);
	float line = max(bar, corner * 0.8) * inside;
	float fill = inside * mix(0.13 * (1.0 - v * 0.7), 0.85 * exp(-v * 1.5), press);
	ALBEDO = mix(color * (0.75 + line * 0.5), hot * (1.1 + line * 1.1), press);
	ALPHA = clamp(fill + line * mix(0.6, 1.0, press), 0.0, 1.0);
}
