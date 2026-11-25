shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
// Прозрачное энергетическое поле (щит, купол, сфера поля): светится по краю.

uniform vec4 color : source_color = vec4(0.3, 0.8, 1.0, 1.0);
uniform float power = 2.0;
uniform float strength = 1.0;
uniform float bands = 0.0;
uniform float scroll = 1.0;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), power);
	float b = 1.0;
	if (bands > 0.0) {
		b = 0.65 + 0.35 * sin(lp.y * bands * 6.28 - TIME * scroll * 4.0);
	}
	ALBEDO = color.rgb * (f * 1.6 + 0.08) * b * strength;
	ALPHA = 1.0;
}
