shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_premul_alpha;
// 검은 수면, 플레이 화면용: 화면을 읽지 않고 겹쳐 그린다. GPU 가 화면 복사본을 만들지 않아 가볍다 (비친 모습은 일렁이지 않는다).
#include "res://gameplay/shaders/abyss.gdshaderinc"
