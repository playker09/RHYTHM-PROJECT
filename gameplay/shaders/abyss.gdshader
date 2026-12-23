shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// 검은 수면, 메뉴와 결과 화면용: 화면을 읽어 비친 모습이 물결에 일렁인다.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
#define WOBBLE
#include "res://gameplay/shaders/abyss.gdshaderinc"
