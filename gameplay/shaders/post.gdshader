shader_type canvas_item;
// 화면 마무리, 흐림 없는 보통 때. 밉맵을 쓰지 않으므로 GPU 가 화면을 단계별로 줄인 복사본을 만들지 않는다.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
#define BLUR 0.0
#include "res://gameplay/shaders/post.gdshaderinc"
