shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// Hold 몸통: 양옆 레일 + 어두운 호박색 유리 + 판정선 쪽으로 흐르는 옅은 물결. held = 누르고 있는 동안 1.
uniform float depth = 34.0;
uniform vec3 color : source_color = vec3(1.0, 0.6, 0.2);
uniform float energy = 1.0;
uniform float alpha = 1.0;
uniform float held = 0.0;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float fw = fwidth(x) * 1.5;
	float rail = smoothstep(0.88 - fw, 0.92, x);
	float d = max(-wp.z, 0.0);
	float near = 1.0 - smoothstep(6.0, 18.0, d);
	// 판정선으로 흘러 들어오는 물결 (먼 쪽은 뭉개지므로 뺀다)
	float v = fract(wp.z * 0.5 - TIME * (1.2 + held * 2.2));
	float flow = smoothstep(0.0, 0.7, v) * (1.0 - smoothstep(0.7, 1.0, v)) * near;
	float glow = held * exp(-d * 0.22);
	vec3 hi = vec3(max(color.r, max(color.g, color.b)));
	vec3 c = color * (0.36 + x * x * 0.22 + flow * 0.16 + glow * 0.45);
	c = mix(c, mix(color, hi, 0.35) * (1.1 + held * 0.3), rail);
	float a = 0.5 + x * x * 0.1 + glow * 0.25 + rail * 0.5;
	ALBEDO = c * energy;
	ALPHA = clamp(a, 0.0, 1.0) * alpha * smoothstep(depth, depth * 0.9, d);
}
