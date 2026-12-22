shader_type canvas_item;
render_mode blend_add;
// 2D 화면(설정)에 놓는 일식의 빛: 얇은 테두리 + 짧은 코로나. 원반 자체는 EclipseDisc 가 그린다.
// reach = 빛살 길이 (0~1). 음량 설정에서 값만큼 길어진다.
uniform float disc = 0.5;              // 원반 반지름 (사각형 반폭의 비율)
uniform float reach = 0.35;

float hash(float n) {
	uint h = uint(int(n) + 4096) * 1597334677u;
	h = (h ^ (h >> 15u)) * 2246822519u;
	return float((h ^ (h >> 13u)) >> 8u) / 16777215.0;
}
// 각도를 따라 도는 잡음 (n 등분, 한 바퀴 돌면 이어진다)
float ring(float a, float n, float seed) {
	float x = a * n;
	float i = floor(x);
	float f = x - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(hash(mod(i, n) + seed), hash(mod(i + 1.0, n) + seed), f);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p) / disc;
	float a = atan(p.x, -p.y) / TAU + 0.5;
	vec2 d = p / max(length(p), 0.001);
	float out_ = max(r - 1.0, 0.0);
	float t = TIME * 0.05;
	// 큰 갈래(천천히 바뀜) 위에 가는 결. 테두리 가까이에서는 고르고 멀어질수록 갈라진다
	float big = mix(ring(a, 17.0, 0.0), ring(a, 17.0, 400.0), 0.5 + 0.5 * sin(t));
	float fine = ring(a, 113.0, 200.0) * 0.55 + ring(a, 241.0, 700.0) * 0.45;
	float len = mix(0.05, 0.24, reach) * (0.75 + big * 0.5);
	float corona = exp(-out_ / len) * 0.42 * mix(1.0, 0.35 + fine * 1.2, smoothstep(0.0, 0.16, out_));
	float bead = pow(max(dot(d, vec2(0.58, -0.81)), 0.0), 60.0);
	float rim = exp(-out_ * 55.0) * (0.55 + 0.45 * smoothstep(-0.6, 0.9, dot(d, vec2(0.58, -0.81))));
	vec3 hue = mix(vec3(0.27, 0.16, 0.62), vec3(0.6, 0.13, 0.42), smoothstep(-0.7, 0.7, d.x));
	vec3 c = hue * corona + vec3(0.95, 0.86, 1.0) * rim * 0.75 + vec3(1.0, 0.92, 1.0) * bead * exp(-out_ * 14.0) * 0.6;
	c *= smoothstep(0.985, 1.0, r) * (1.0 - smoothstep(0.72, 1.0, length(p)));
	COLOR = vec4(c, COLOR.a);
}
