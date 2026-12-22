shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Огненный след ускорения: языки бегут от шара назад. UV.y — 0 у шара, 1 на конце.

uniform vec4 hot : source_color = vec4(1.0, 0.86, 0.4, 1.0);
uniform vec4 cool : source_color = vec4(1.0, 0.24, 0.05, 1.0);
uniform float clock = 0.0;
uniform float power = 0.0;

float h2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	float k = UV.y;
	VERTEX.xz *= 1.0 + 0.16 * sin(clock * 31.0 + k * 9.0) * k;
	VERTEX.y *= power;
}

void fragment() {
	float n = vn(vec2(UV.x * 8.0, UV.y * 3.0 - clock * 7.0));
	n = n * 0.65 + 0.35 * vn(vec2(UV.x * 16.0, UV.y * 6.0 - clock * 12.0));
	float a = smoothstep(UV.y * 0.9, UV.y * 0.9 + 0.35, n + 0.12) * (1.0 - UV.y * UV.y) * smoothstep(0.0, 0.12, UV.y);
	ALBEDO = mix(cool.rgb, hot.rgb, clamp(a * 1.3 - UV.y * 0.6, 0.0, 1.0)) * a * power * 1.05;
}
