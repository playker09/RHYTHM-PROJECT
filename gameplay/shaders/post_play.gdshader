shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// 화면 마무리, 플레이 화면용: 화면을 읽지 않고 겹쳐 그린다. GPU 가 화면 복사본을 만들지 않아 가볍다.
// post.gdshaderinc 와 같은 비네트/발광/그레인/어둡게. 화면을 읽어야 하는 색수차와 글리치 1 은 없다 (글리치 1 이 켜지면 Stage 가 post.gdshader 로 바꾼다).
uniform float dim = 0.0;
uniform float vignette = 0.55;
uniform vec2 flash = vec2(0.0);
uniform vec3 flash_left = vec3(0.56, 0.48, 1.0);
uniform vec3 flash_right = vec3(1.0, 0.31, 0.62);
uniform vec3 ink : source_color = vec3(0.027, 0.024, 0.05);

void fragment() {
	vec2 d = SCREEN_UV - 0.5;
	float keep = (1.0 - dot(d, d) * vignette * 1.5) * (1.0 - dim);
	vec3 add = (flash_left * flash.x * pow(1.0 - SCREEN_UV.x, 2.6) + flash_right * flash.y * pow(SCREEN_UV.x, 2.6)) * 0.42;
	add = mix(add, ink, dim);
	vec2 p = floor(FRAGCOORD.xy) + floor(fract(TIME) * 60.0) * 5.588238;
	add += fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))) * 0.005;      // 그레인
	COLOR = vec4(add, 1.0 - keep);      // 결과 = add + 뒤의 화면 * keep
}
