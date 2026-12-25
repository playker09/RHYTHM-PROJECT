shader_type canvas_item;
render_mode unshaded, blend_disabled;
// 채보 연출 glitch. HUD 까지 다 그린 화면을 읽어서 찢는다. 화면 전체가 아니라 GlitchView 가 놓은 띠와 조각만 그린다.
// 꼭짓점 색 = 띠마다 다른 값: r 밀린 거리, g 색이 갈라진 거리(화면 폭의 비율), b 빛줄기 길이(부호 = 방향), a 빛줄기 세기(-1 = 안 찢긴 곳).
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform vec4 disc;                  // 일식 원반: 가운데 x y, 반지름 x y
uniform vec3 left_tint : source_color = vec3(0.56, 0.48, 1.0);
uniform vec3 right_tint : source_color = vec3(1.0, 0.31, 0.62);
varying flat vec4 band;

float luma(vec3 c) { return dot(c, vec3(0.3, 0.5, 0.2)); }

void vertex() {
	band = COLOR;
}

void fragment() {
	vec2 at = vec2(SCREEN_UV.x - band.r, SCREEN_UV.y);
	vec3 c = textureLod(screen_tex, at, 0.0).rgb;
	// 밝은 것의 가장자리에만 색이 새어 나온다: 왼쪽은 보라, 오른쪽은 자홍. 안쪽 색(노트 종류)은 그대로
	float base = luma(c);
	float l = luma(textureLod(screen_tex, at + vec2(band.g, 0.0), 0.0).rgb);
	float r = luma(textureLod(screen_tex, at - vec2(band.g, 0.0), 0.0).rgb);
	c += left_tint * max(l - base, 0.0) * 0.95 + right_tint * max(r - base, 0.0) * 0.95;
	if (band.b != 0.0) {
		// 일식 테두리의 빛이 옆으로 길게 찢어진다. 멀어질수록 보라/자홍으로 식는다
		float side = sign(band.b);
		float h = (at.y - disc.y) / disc.w;
		float rim = disc.x + side * disc.z * sqrt(max(1.0 - h * h, 0.0)) * 1.012;
		float d = (at.x - rim) / band.b;
		if (d > 0.0 && d < 1.0) {
			vec3 tint = side < 0.0 ? left_tint : right_tint;
			vec3 s = max(textureLod(screen_tex, vec2(rim, at.y), 0.0).rgb, tint * 0.75);
			c = max(c, mix(tint * max(luma(s), 0.6), s, (1.0 - d) * (1.0 - d)) * (1.0 - d) * band.a);
		}
	}
	if (band.a >= 0.0) {
		c *= 1.0 - 0.25 * step(0.5, fract(FRAGCOORD.y / 3.0));      // 찢긴 조각의 가는 주사선
	}
	COLOR = vec4(c, 1.0);
}
