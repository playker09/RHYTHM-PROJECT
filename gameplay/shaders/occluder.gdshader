shader_type spatial;
render_mode unshaded, cull_disabled;
// 길 바로 밑의 검은 가림막. 화면에는 보이지 않는다(길이 그 위를 완전히 덮는다). 길에 가려질 회랑/물/하늘을 GPU 가 아예 계산하지 않게 한다.
void fragment() {
	ALBEDO = vec3(0.0);
}
