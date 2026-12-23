shader_type spatial;
render_mode unshaded, cull_back;
// 멀리 떠다니는 결정 조각(MultiMesh). 면 방향으로 가짜 반사광을 낸다.
// 회랑과 같은 일식 역광을 받고 먼 곳은 대기색에 묻힌다. INSTANCE_CUSTOM: x = 위상, z = 회전 속도.
#include "res://gameplay/shaders/atmosphere.gdshaderinc"
uniform float pulse = 0.0;
uniform float fade_far = 170.0;
uniform float scroll = 0.0;
uniform float range_z = 180.0;
uniform float calm = 0.0;              // 1 = 플레이 중: 반사광을 거의 끈다 (노트로 착각하지 않게)
uniform float amount = 1.0;            // 조각 크기 (0 = 사라짐, 결과 화면)
varying vec3 wn;
varying vec3 wpos;

void vertex() {
	float ph = INSTANCE_CUSTOM.x * 6.283;
	float sp = 0.15 + INSTANCE_CUSTOM.z * 0.35;
	float a = TIME * sp + ph;
	mat3 ry = mat3(vec3(cos(a), 0.0, -sin(a)), vec3(0.0, 1.0, 0.0), vec3(sin(a), 0.0, cos(a)));
	float b = TIME * sp * 0.6 + ph * 2.0;
	mat3 rx = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(b), sin(b)), vec3(0.0, -sin(b), cos(b)));
	vec3 v = ry * rx * VERTEX * amount;
	vec3 n = ry * rx * NORMAL;
	vec4 w = MODEL_MATRIX * vec4(v, 1.0);
	// 카메라 쪽으로 천천히 흘러오고, 지나가면 뒤로 돌아간다
	w.z = mod(w.z + scroll + range_z, range_z) - range_z + 12.0;
	w.y += sin(TIME * 0.3 + ph) * 0.6;
	w.xyz = lens(w.xyz, CAMERA_POSITION_WORLD);
	wpos = w.xyz;
	wn = normalize(mat3(MODEL_MATRIX) * n);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * w;
}

void fragment() {
	vec3 view_dir = normalize(wpos - CAMERA_POSITION_WORLD);
	vec3 tone = atmo_tone(view_dir);
	vec3 n = normalize(wn);
	float nv = clamp(dot(n, -view_dir), 0.0, 1.0);
	float ang = acos(clamp(-reflect(view_dir, n).z, -1.0, 1.0));
	float sheen = exp(-ang * 2.4) * (0.15 + 0.85 * pow(1.0 - nv, 2.0));
	vec3 c = tone * 0.006 + mix(tone, vec3(1.0, 0.92, 1.0), 0.5) * sheen * mix(1.1, 0.1, calm);
	float d = max(-wpos.z, 0.0);
	float fog = max(1.0 - exp(-d * d / 5200.0), smoothstep(fade_far * 0.7, fade_far * 0.95, d));
	ALBEDO = mix(c, atmosphere(view_dir, pulse, fog), fog);
}
