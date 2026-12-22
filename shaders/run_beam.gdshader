shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Лучи прожекторов: конусом расходятся кверху, мягкие по краям. Цвет у каждого экземпляра свой.

varying float up;

void vertex() {
	up = VERTEX.y + 0.5;
	VERTEX.x *= 0.22 + up * 1.5;
}

void fragment() {
	float across = 1.0 - abs(UV.x - 0.5) * 2.0;
	float a = smoothstep(0.0, 1.0, across) * pow(1.0 - up, 1.6) * smoothstep(0.0, 0.06, up);
	ALBEDO = COLOR.rgb * a * (1.0 - smoothstep(60.0, 100.0, -VERTEX.z));
}
