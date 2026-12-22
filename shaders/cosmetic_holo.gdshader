shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Голограммы и поля: цвет в вершинах, UV.x — плотность. Бегущие строки, лёгкое мерцание.
uniform vec4 pole : source_color = vec4(0.0, 0.9, 1.0, 1.0);
uniform float power = 1.0;
uniform float lines = 60.0;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 c = mix(COLOR.rgb, pole.rgb, UV.y);
	float scan = lines <= 0.0 ? 1.0 : 0.72 + 0.28 * sin((lp.y + lp.z) * lines * 6.28318 - TIME * 7.0);
	ALBEDO = c * 1.7;
	ALPHA = clamp(UV.x * scan * power, 0.0, 1.0);
}
