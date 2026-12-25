shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// 지직거리는 필드의 조각. UV = 조각 안의 자리(가장자리마다 밝은 선), UV2.x = 0 조각 / 1 갈라진 색 / 2 새어 나온 빛줄기.
uniform float depth = 34.0;
uniform vec3 edge : source_color = vec3(0.75, 0.97, 1.0);
uniform float air_z = 1.0;
uniform float tick = 0.0;
varying vec3 wp;
varying flat float kind;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	kind = UV2.x;
}

void fragment() {
	float d = max(air_z - wp.z, 0.0);
	float far = smoothstep(depth, depth * 0.85, d);
	if (kind > 1.5) {
		ALBEDO = COLOR.rgb;
		ALPHA = COLOR.a * COLOR.a * far;
	} else {
		vec2 px = min(UV, 1.0 - UV) / max(fwidth(UV), vec2(1e-5));
		float side = 1.0 - smoothstep(1.6, 2.8, px.x);
		float cut = 1.0 - smoothstep(0.7, 1.7, px.y);
		float rim = max(side, cut * 0.85);
		if (kind > 0.5) {
			ALBEDO = COLOR.rgb * 1.4;
			ALPHA = (0.05 + rim * 0.95) * COLOR.a * far;
		} else {
			// 안쪽: 잡음 칸 + 가는 주사선
			float near = exp(-d * 0.1);
			float grain = hash(floor(vec2(UV.x * 28.0, UV.y * 5.0)) + tick);
			float bits = step(0.8, grain) * (0.35 + 0.65 * fract(grain * 37.0)) * near;
			float scan = step(0.5, fract(UV.y * 7.0)) * near;
			ALBEDO = mix(COLOR.rgb * (0.9 + bits * 0.9), edge * 2.2, rim);
			ALPHA = clamp(0.22 + bits * 0.22 + scan * 0.1 + rim, 0.0, 1.0) * COLOR.a * far;
		}
	}
}
