shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// 입체 노트(깎인 판). 면마다 밝기가 다르다: COLOR.r = 면 밝기, COLOR.g = 윗면 여부. UV = 윗면 좌표.
// 윗면은 노트 색이 꽉 찬 유리, 둘레와 가운데 심만 밝다. 카메라 쪽 앞면이 가장 밝아 판정 위치가 먼저 읽힌다.
uniform float depth = 34.0;
uniform vec3 color : source_color = vec3(0.6, 0.94, 1.0);
uniform float energy = 1.0;
uniform float alpha = 1.0;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float face = COLOR.r;
	float top = COLOR.g;
	vec2 p = (UV - 0.5) * 2.0;
	// 하이라이트는 노트 색의 밝기를 따른다 (MISS처럼 어두운 색이면 흰 심도 같이 어두워진다)
	vec3 hi = vec3(max(color.r, max(color.g, color.b)));
	vec3 deep = color * mix(color, vec3(1.0), 0.45);                          // 채도를 올린 본색
	float far = smoothstep(14.0, 26.0, -wp.z);               // 멀면 무늬가 뭉개지므로 한 가지 밝은 색으로
	vec3 top_c = deep * mix(0.42, 0.8, UV.y);
	float seam = (1.0 - smoothstep(0.1, 0.2, abs(p.y))) * (1.0 - smoothstep(0.5, 0.62, abs(p.x)));
	top_c = mix(top_c, hi, seam * 0.85);
	float border = max(smoothstep(0.7, 0.84, abs(p.y)), smoothstep(0.945, 0.975, abs(p.x)));
	top_c = mix(top_c, mix(color, hi, 0.45), border);
	top_c = mix(top_c, mix(color, hi, 0.3), far * 0.8);
	vec3 side_c = mix(deep * 0.18, mix(color, hi, 0.55) * 1.15, face);
	ALBEDO = mix(side_c, top_c, top) * energy;
	ALPHA = alpha * smoothstep(depth, depth * 0.9, max(-wp.z, 0.0));
}
