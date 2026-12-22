shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Хрупкие стёкла, кристаллы и энергетические барьеры: прозрачные, с ярким краем и бегущим бликом.

uniform float clock = 0.0;
varying vec3 mp;
varying float lamp;

void vertex() {
	mp = VERTEX;
	lamp = UV2.y;
}

void fragment() {
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 2.0);
	float glint = pow(max(0.0, 1.0 - abs(fract((mp.x + mp.z) * 0.32 - clock * 0.45) - 0.5) * 2.6), 6.0);
	ALBEDO = COLOR.rgb * (0.55 + lamp + rim) + vec3(glint);
	ALPHA = clamp(0.3 + 0.45 * rim + glint * 0.6, 0.0, 0.92);
}
