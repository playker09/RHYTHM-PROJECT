shader_type spatial;
render_mode unshaded, cull_disabled;
// 길 양옆의 검은 금속: 레일 / 기운 판 / 바깥 테. 스스로 빛나지 않고 소실점의 일식 빛이 결을 따라 얇게 비친다.
// COLOR.r = 부위 (0 레일, 0.5 판, 1 바깥 테). UV.x = 그 부위 안에서 안쪽 0 -> 바깥 1.
#include "res://gameplay/shaders/atmosphere.gdshaderinc"
uniform float depth = 34.0;
uniform float rim_end = 0.0;       // 1 = 일식 테두리에서 끝난다
uniform vec3 rim : source_color = vec3(0.56, 0.48, 1.0);
uniform vec4 segments[16];         // BPM 구간마다 (시작 거리, 그 구간의 마디 하나까지 거리, 마디 간격, 그 마디의 번호). 판 이음매가 마디마다 지나간다
uniform int segment_count = 0;
uniform float travel = 0.0;        // 지금까지 지나온 거리 (m, 결이 되풀이되는 길이로 감은 값)
uniform float pulse = 0.0;
uniform float flash = 0.0;         // 연출 발광 0~1
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	float x = UV.x;
	float d = -wp.z;
	float is_rail = step(COLOR.r, 0.25);
	float is_lip = step(0.75, COLOR.r);
	float is_plate = 1.0 - is_rail - is_lip;
	vec3 n = normalize(wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);

	// 판 한 장 = 한 마디. 장마다 아주 조금 다르게 기울어 비치는 빛이 이음매에서 어긋난다
	vec4 s = segments[0];
	for (int i = 1; i < segment_count; i++) {
		if (d < segments[i].x) break;
		s = segments[i];
	}
	float spacing = max(s.z, 0.001);
	float u = (d - s.y) / spacing;
	float id = floor(u) + s.w;
	float q = fract(u) * spacing;
	float fz = fwidth(d) * 1.2;
	float seen = 1.0 - smoothstep(0.35, 1.4, fz);
	float tilt = (atmo_hash(vec2(mod(id, 64.0), 7.0)) - 0.5) * 0.07;
	n = normalize(n + vec3(tilt, tilt * 0.6, 0.0) * is_plate);

	// 결: 길 방향으로 길게 늘어난 잔 흠집
	float gx = x * mix(8.0, 210.0, is_plate);
	float grain = atmo_noise(vec2(gx, (d + travel) * 0.12));
	grain = mix(0.5, grain, 1.0 - smoothstep(0.25, 0.9, fwidth(gx)));      // 멀어서 결이 픽셀보다 가늘어지면 고르게

	// 일식 하나를 광원으로 한 반사. 결을 따라 세로로 길게 늘어난다
	vec3 r = reflect(-v, n);
	float ax = atan(r.x, -r.z);
	float ay = asin(clamp(r.y, -1.0, 1.0)) - lift;
	float fres = 0.05 + 0.95 * pow(1.0 - clamp(abs(dot(n, v)), 0.0, 1.0), 4.0);
	float wide = exp(-abs(ax) * 3.4) * exp(-abs(ay) * 2.4);
	float tight = exp(-ax * ax * 160.0) * exp(-abs(ay) * 5.0);
	vec3 tone = mix(rim, atmo_tone(r), 0.35);
	vec3 hot = mix(rim, vec3(1.0, 0.95, 1.0), 0.6);
	float far = smoothstep(2.0, depth * 0.8, d);
	float fx = fwidth(x) * 1.1;
	vec3 c = vec3(0.0035, 0.003, 0.006) * (0.85 + grain * 0.3);
	c += tone * wide * fres * (0.4 + grain * 0.25) * 0.6;
	c += hot * tight * fres * (0.5 + grain * 0.6) * 0.42;
	// 접힌 면: 위쪽 판은 일식을 더 바로 보고, 접힌 선에 가는 빛이 걸린다
	float fold = abs(x - 0.598);
	c += mix(rim, vec3(1.0), 0.35) * is_plate * (1.0 - smoothstep(0.003, 0.004 + fx, fold)) * (0.02 + 0.2 * far);
	c += tone * is_plate * smoothstep(0.6, 0.62, x) * (1.0 - smoothstep(0.6, 1.0, x) * 0.6) * (0.006 + 0.03 * far);

	// 레일: 깎인 모서리 하나에만 가는 빛이 걸린다. 멀수록(일식에 가까울수록) 밝다
	float edge = 1.0 - smoothstep(0.05, 0.05 + fx, abs(x - 0.3));
	c += mix(rim, vec3(1.0), 0.25) * edge * is_rail * mix(0.5, 1.15, far) * (0.9 + pulse * 0.1);
	c += rim * is_rail * smoothstep(0.35, 0.0, x) * 0.05;

	// 판: 레일 곁의 옅은 빛 + 마디 이음매(어두운 틈 + 빛을 받는 앞 모서리)
	c += rim * is_plate * exp(-x * 9.0) * (0.03 + pulse * 0.012);
	c *= 1.0 - is_plate * (1.0 - smoothstep(0.0, 0.03, x)) * 0.85;      // 레일과 만나는 구석은 그늘
	float gap = (1.0 - smoothstep(0.035, 0.035 + fz, min(q, spacing - q))) * seen;
	float catch_ = smoothstep(0.03, 0.05 + fz, q) * (1.0 - smoothstep(0.06, 0.08 + fz * 1.5, q)) * seen;
	c *= 1.0 - gap * 0.85 * (1.0 - is_rail);
	c += hot * catch_ * (1.0 - is_rail) * (0.05 + 0.12 * far) * (1.0 - x * 0.5 * is_plate);

	// 바깥 테: 모서리에 걸린 실 같은 빛
	float lip = 1.0 - smoothstep(0.1, 0.1 + fx, abs(x - 0.5));
	c += rim * lip * is_lip * mix(0.12, 0.6, far);

	// 연출 발광
	c += mix(rim, vec3(1.0), 0.2) * flash * (is_plate * (exp(-x * 3.0) * 0.6 + 0.06 + catch_ * 0.6) + is_rail * 0.8 + is_lip * lip * 0.8);

	c *= 1.0 - is_rail * smoothstep(0.7, 0.74, x);      // 레일 바깥 옆면은 판 쪽을 보므로 어둡다
	c *= 1.0 - smoothstep(1.6, 6.0, wp.z) * 0.6;
	ALBEDO = dither(c, FRAGCOORD.xy);
	ALPHA = smoothstep(depth, depth * 0.62, max(d, 0.0)) * mix(1.0, rim_mask(wp, CAMERA_POSITION_WORLD), rim_end);
}
