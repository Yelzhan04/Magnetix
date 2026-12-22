shader_type canvas_item;
// Свечение по краям экрана INFINITE RUN: ускорение, перегрузка, предупреждение об ударе.

uniform vec4 color : source_color = vec4(1.0, 0.2, 0.2, 1.0);
uniform float strength = 0.0;

void fragment() {
	vec2 p = abs(UV - 0.5) * 2.0;
	float e = max(pow(p.x, 4.0), pow(p.y, 7.0) * 0.8);
	COLOR = vec4(color.rgb, clamp(e * strength, 0.0, 0.85));
}
