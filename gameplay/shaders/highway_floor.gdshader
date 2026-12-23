shader_type spatial;
render_mode unshaded, cull_disabled;
// 하이웨이 바닥: 검은 유리 + 레인 선 + 실제 박자에 맞춰 흐르는 박자선/마디선 + 일식 반사 + 누른 레인 빛.
#include "res://gameplay/shaders/atmosphere.gdshaderinc"
uniform float depth = 34.0;
uniform float rim_end = 0.0;       // 1 = 일식 테두리에서 길이 끝난다
uniform float lane_w = 1.1;
uniform float half_w = 2.2;
uniform vec4 segments[16];         // BPM 구간마다 (시작 거리, 그 구간의 박 하나까지 거리, 박 간격, 마디 하나까지 거리) m. 가까운 것부터
uniform int segment_count = 0;
uniform float pulse = 0.0;
uniform vec4 press = vec4(0.0);
uniform vec3 tone_left : source_color = vec3(0.56, 0.48, 1.0);
uniform vec3 tone_right : source_color = vec3(1.0, 0.31, 0.62);
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 선 하나. px = 그 자리에서 화면 1픽셀의 길이 (m). 거리 자체의 미분은 선 한가운데서 0이 되어 선이 끊겨 보인다
float line(float dist, float w, float px) {
	return 1.0 - smoothstep(w, w + px * 1.3, dist);
}

void fragment() {
	float z = wp.z;
	float d = max(-z, 0.0);
	float u = clamp(wp.x / (half_w * 2.0) + 0.5, 0.0, 1.0);
	vec3 tone = mix(tone_left, tone_right, u);
	float far_soft = 1.0 - smoothstep(10.0, depth, d) * 0.6;

	// 유리 바탕: 가운데가 살짝 밝고, 먼 쪽은 일식 빛을 받아 물든다
	vec3 c = vec3(0.0022, 0.002, 0.007);
	c += tone * 0.004 * (1.0 - abs(u - 0.5) * 1.4);
	c += tone * smoothstep(8.0, depth, d) * (0.02 + pulse * 0.012);
	// 중앙으로 내려오는 일식 반사 띠
	c += mix(tone, vec3(1.0), 0.5) * exp(-abs(wp.x) * 1.6) * smoothstep(4.0, depth, d) * (0.012 + pulse * 0.014);

	// 양쪽 레일이 유리에 비친 빛
	c += tone_left * exp(-(wp.x + half_w) * 5.0) * 0.05 * far_soft;
	c += tone_right * exp(-(half_w - wp.x) * 5.0) * 0.05 * far_soft;

	// 레인 선 (먼 곳에서 한 덩어리로 뭉치기 전에 지운다)
	float thin = 1.0 - smoothstep(0.12, 0.5, fwidth(wp.x / lane_w));
	float lx = wp.x / lane_w;
	float dl = abs(fract(lx + 0.5) - 0.5) * lane_w;
	float inside = step(abs(wp.x), half_w - lane_w * 0.5);      // 양 끝은 레일이 맡는다
	c += vec3(0.5, 0.52, 0.95) * line(dl, 0.008, fwidth(wp.x)) * 0.14 * far_soft * thin * inside;
	// 레인 선 옆 옅은 번짐
	c += vec3(0.4, 0.4, 0.9) * exp(-dl * 26.0) * 0.012 * far_soft * inside;

	// 박자선 / 마디선 (판정선 위쪽에만)
	if (z < 0.0) {
		vec4 s = segments[0];
		for (int i = 1; i < segment_count; i++) {
			if (d < segments[i].x) break;
			s = segments[i];
		}
		float beat_len = max(s.z, 0.001);
		float q = fract((d - s.y) / beat_len);
		float beat_d = min(q, 1.0 - q) * beat_len;
		float qb = fract((d - s.w) / (beat_len * 4.0));
		float bar_d = min(qb, 1.0 - qb) * beat_len * 4.0;
		float crowd = 1.0 - smoothstep(0.6, 1.8, fwidth(d));      // 아주 먼 곳의 가로선은 일식 밑에 걸린 막대처럼 보이므로 지운다
		c += vec3(0.4, 0.42, 0.8) * line(beat_d, 0.008, fwidth(d)) * 0.05 * far_soft * crowd;
		c += mix(tone, vec3(1.0), 0.55) * (line(bar_d, 0.014, fwidth(d)) * 0.2 + exp(-bar_d * 5.0) * 0.022) * far_soft * crowd;
	}

	// 판정선 주변 빛
	c += vec3(0.5, 0.75, 1.0) * exp(-abs(z) * 2.0) * (0.03 + pulse * 0.05);

	// 누른 레인: 판정선에서 안쪽으로 번지는 빛
	float id = clamp(floor(lx + 2.0), 0.0, 3.0);
	float pr = id < 0.5 ? press.x : (id < 1.5 ? press.y : (id < 2.5 ? press.z : press.w));
	float cx = 1.0 - pow(abs(fract(lx) - 0.5) * 2.0, 4.0);
	c += vec3(0.5, 0.86, 1.0) * pr * cx * exp(-d * 0.26) * exp(-max(z, 0.0) * 2.5) * 0.2;

	// 카메라 아래쪽은 어둡게 가라앉힌다
	c *= 1.0 - smoothstep(1.6, 6.0, z) * 0.75;

	ALBEDO = dither(c, FRAGCOORD.xy);
	ALPHA = smoothstep(depth, depth * 0.93, d) * mix(1.0, rim_mask(wp, CAMERA_POSITION_WORLD), rim_end);
}
