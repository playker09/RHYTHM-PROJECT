shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// 회랑 아래의 검은 수면. 아래에 놓인 뒤집힌 구조물과 하늘을 잔물결로 흔들어 비춘다.
#include "res://gameplay/shaders/atmosphere.gdshaderinc"
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float scroll = 0.0;            // 0~64 로 되풀이 (물결 파장은 64의 약수)
uniform float pulse = 0.0;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float wave(vec2 p, float nx, float nz, float sp) {
	return sin((p.x * nx + p.y * nz) * 0.0981748 + TIME * sp);
}

void fragment() {
	vec2 q = vec2(wp.x, wp.z - scroll);
	float dist = length(wp - CAMERA_POSITION_WORLD);
	float calm = exp(-dist * 0.014);
	float w1 = wave(q, 3.0, 9.0, 0.9) + wave(q, -5.0, 14.0, -1.2);
	float w2 = wave(q, 11.0, 23.0, 1.7) + wave(q, -17.0, 31.0, -2.1);
	vec2 off = vec2(w1 * 0.0016 + w2 * 0.0009, w1 * 0.006 + w2 * 0.004) * calm;
	vec3 view_dir = normalize(wp - CAMERA_POSITION_WORLD);
	vec3 refl = textureLod(screen_tex, SCREEN_UV + off, 0.0).rgb;
	float grazing = pow(1.0 - abs(view_dir.y), 3.0);
	vec3 c = refl * mix(0.25, 0.8, grazing);
	// 물결 마루에 걸리는 일식 빛
	float crest = smoothstep(1.3, 2.6, w1 * 0.7 + w2 * 0.7) * calm;
	c += atmosphere(normalize(vec3(view_dir.x, -view_dir.y * 0.4, view_dir.z)), pulse) * crest * 0.55;
	// 수평선에서 하늘과 이어지게
	c = mix(c, atmosphere(view_dir, pulse), smoothstep(90.0, 260.0, dist));
	// 일식 둘레는 물결로 흔들지 않는다 (테두리가 깨져 보임)
	float a = acos(clamp(-view_dir.z, -1.0, 1.0));
	c = mix(atmosphere(view_dir, pulse), c, smoothstep(ECLIPSE_R * 1.1, ECLIPSE_R * 1.9, a));
	ALBEDO = c;
}
