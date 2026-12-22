shader_type canvas_item;
// 원반 안 그림의 명암: 가장자리로 갈수록 그늘지고, 햇빛이 새는 쪽(sun) 가장자리에만 빛이 얇게 걸린다.
uniform vec2 sun = vec2(0.7, 0.7);      // 화면 방향 (위가 +)
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float side = dot(vec2(p.x, -p.y) / max(r, 0.001), sun);                  // 1 = 해 쪽, -1 = 반대쪽
	float shade = smoothstep(0.35, 1.0, r) * mix(0.86, 0.34, smoothstep(-0.7, 0.9, side));
	shade = max(shade, smoothstep(0.93, 1.0, r) * 0.7);
	float lit = smoothstep(0.74, 0.97, r) * (1.0 - smoothstep(0.97, 1.0, r)) * pow(max(side, 0.0), 5.0) * 0.4;
	vec3 c = mix(vec3(0.012, 0.008, 0.024), vec3(1.0, 0.88, 0.97), lit / max(lit + shade, 0.001));
	COLOR = vec4(c, clamp(lit + shade, 0.0, 1.0));
}
