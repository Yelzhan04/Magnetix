shader_type spatial;
render_mode blend_mix, cull_disabled, specular_schlick_ggx;
// Модели косметики (ауры, компаньоны, детали шаров): цвет в вершинах, UV.x — свечение,
// UV.y = 1 — деталь цвета полюса. Один материал на все детали модели.
uniform vec4 pole : source_color = vec4(0.0, 0.9, 1.0, 1.0);
uniform float metal = 0.25;
uniform float rough = 0.3;

void fragment() {
	vec3 c = mix(COLOR.rgb, pole.rgb, UV.y);
	ALBEDO = c;
	METALLIC = metal * (1.0 - UV.x);
	ROUGHNESS = rough;
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	EMISSION = c * (0.22 + 1.5 * UV.x) + vec3(rim * 0.22);
}
