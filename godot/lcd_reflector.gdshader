shader_type canvas_item;
// LCD 반사판 질감: 바탕색 + 미세 입자 + 넓은 얼룩 + 가장자리 어두움 (움직이지 않음)
uniform vec4 base_color : source_color = vec4(0.76, 0.78, 0.73, 1.0);
uniform float grain = 0.035;
uniform float blotch = 0.03;
uniform float vignette = 0.12;
uniform vec2 resolution = vec2(1920.0, 1080.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x),
		mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	vec2 px = UV * resolution;
	float g = hash(floor(px / 1.5)) - 0.5;
	float b = vnoise(px / 260.0) * 0.6 + vnoise(px / 90.0) * 0.4 - 0.5;
	vec2 d = UV - 0.5;
	float v = 1.0 - vignette * smoothstep(0.25, 0.75, length(d * vec2(1.0, resolution.y / resolution.x)) * 1.4);
	vec3 c = base_color.rgb * v + g * grain + b * blotch;
	COLOR = vec4(c, 1.0);
}
