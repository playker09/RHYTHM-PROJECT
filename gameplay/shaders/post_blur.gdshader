shader_type canvas_item;
// 화면 마무리, 화면을 흐릴 때 (Stage.set_post 의 blur > 0)
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur = 0.0;           // mip 단계
#define BLUR blur
#include "res://gameplay/shaders/post.gdshaderinc"
