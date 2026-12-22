shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, depth_test_disabled;
// 타격 이펙트. progress 0 -> 1. 노트 종류마다 모양이 다르고, 옆 레인의 노트를 가리지 않는다.
// shape 0 = 레인 노트: 노트 자리의 판이 앞뒤로 벌어진다 / 1 = 플릭: 튕긴 방향으로 지나가는 빛 / 2 = 공중 틱: 작은 마름모
uniform vec3 color : source_color = vec3(1.0, 0.88, 0.54);
uniform vec2 size = vec2(1.6, 2.4);       // 판 크기 (m)
uniform float lane_w = 1.1;
uniform float progress = 0.0;
uniform float power = 1.0;
uniform float shape = 0.0;
uniform float dir = 1.0;                  // 플릭 방향 (+1 오른쪽)

void fragment() {
	vec2 p = (UV - 0.5) * size;
	float t = progress;
	float inv = 1.0 - t;
	float ease = 1.0 - inv * inv * inv;
	float g = 0.0;
	float white = 0.0;
	if (shape < 0.5) {
		vec2 b = vec2(lane_w * 0.46, 0.2 + ease * 0.62);
		vec2 q = abs(p) - b;
		float sd = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
		float edge = exp(-abs(sd) * 34.0) * inv * inv * 1.5;
		float fill = (1.0 - smoothstep(-0.02, 0.02, sd)) * inv * inv * inv * 0.4;
		float core = exp(-abs(p.y) * 16.0) * (1.0 - smoothstep(lane_w * 0.4, lane_w * 0.62, abs(p.x))) * inv * inv * inv * 0.9;
		g = edge + fill + core;
		white = core * 0.5 + edge * 0.2;
	} else if (shape < 1.5) {
		float x = p.x * dir / (size.x * 0.5);
		float head = mix(-0.7, 0.96, ease);
		float back = head - x;
		float trail = step(0.0, back) * exp(-back * 2.2);
		float thin = exp(-abs(p.y) * (26.0 + 30.0 * max(back, 0.0)));
		float wide = exp(-abs(p.y) * 7.0) * 0.16;
		float tip = exp(-length(vec2(back * size.x * 0.5, p.y * 1.5)) * 9.0) * 1.4;
		g = (trail * (thin * 1.8 + wide) + tip) * inv * smoothstep(1.0, 0.8, abs(x)) * smoothstep(0.5, 0.35, abs(UV.y - 0.5));
		white = tip * 0.6 + thin * trail * 0.4;
	} else {
		float r = abs(p.x) + abs(p.y);
		g = exp(-abs(r - (0.18 + ease * 0.32)) * 40.0) * inv * inv;
	}
	ALBEDO = mix(color, vec3(1.0), clamp(white, 0.0, 0.75)) * g * power;
	ALPHA = 1.0;
}
