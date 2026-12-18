shader_type canvas_item;
// 그림의 색은 버리고 모양(알파)만 남겨 지정한 색으로 칠함
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	COLOR = vec4(tint.rgb, tint.a * texture(TEXTURE, UV).a);
}
