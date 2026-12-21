shader_type spatial;
render_mode blend_mix, cull_back, specular_schlick_ggx;
// Пол трассы в мировых координатах (1 ед. = 100 px).
// mode: 0 неон-сетка, 1 стекло с гексами (sci-fi), 2 поп-арт растр, 3 ар-деко мрамор, 4 опорная пластина конструктора

uniform int mode = 0;
uniform vec4 base_color : source_color = vec4(0.04, 0.05, 0.1, 1.0);
uniform vec4 line_color : source_color = vec4(0.2, 0.6, 1.0, 1.0);
uniform vec4 accent_color : source_color = vec4(1.0, 0.2, 0.4, 1.0);
uniform float line_energy = 1.0;
uniform float half_width = 3.2;
uniform float roughness_v = 0.3;
uniform float metallic_v = 0.6;
uniform float alpha_v = 1.0;
uniform float pulse = 0.0;
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 0.0);
// Дешёвая замена точечным источникам и теням (качество «авто/экономное»):
// свечение шара и вспышек на полу и мягкое пятно-тень под шаром — без лишних проходов отрисовки.
uniform vec3 ball_pos = vec3(0.0, 0.0, -100.0);
uniform vec4 ball_glow : source_color = vec4(0.0);
uniform float ball_range = 1.6;
uniform float blob = 0.0;
uniform vec2 blob_offset = vec2(0.12, 0.16);
uniform vec3 flash_pos = vec3(0.0, 0.0, -100.0);
uniform vec4 flash_glow : source_color = vec4(0.0);
uniform float flash_range = 3.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1, 0)), f.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), f.x), f.y);
}

float grid_line(vec2 p, float cell, float w) {
	vec2 g = abs(fract(p / cell + 0.5) - 0.5) * cell;
	return 1.0 - smoothstep(0.0, w, min(g.x, g.y));
}

void fragment() {
	vec2 p = wp.xy;
	float edge_d = half_width - abs(p.x);
	vec3 col = base_color.rgb;
	vec3 em = vec3(0.0);
	float rough = roughness_v;
	float met = metallic_v;
	if (mode == 0) {
		float g = grid_line(p, 0.8, 0.025);
		float big = grid_line(p, 3.2, 0.04);
		float scan = smoothstep(0.3, 0.0, abs(fract(p.y * 0.08 - TIME * 0.35) - 0.5));
		em = line_color.rgb * (g * 0.15 + big * 0.28) * line_energy * (0.7 + 0.6 * scan);
		em += line_color.rgb * smoothstep(0.25, 0.0, abs(edge_d - 0.05)) * 0.8 * line_energy;
	} else if (mode == 1) {
		vec2 q = p * 1.36;
		q.x += 0.21 * sin(p.y * 1.6 - TIME) * (1.0 - smoothstep(0.2, 3.2, abs(p.x)));
		vec2 r = vec2(1.0, 1.732);
		vec2 a = mod(q, r) - r * 0.5;
		vec2 b = mod(q - r * 0.5, r) - r * 0.5;
		vec2 gv = dot(a, a) < dot(b, b) ? a : b;
		float hex = max(abs(gv.y) * 0.866 + abs(gv.x) * 0.5, abs(gv.x));
		float l = smoothstep(0.464, 0.50, hex);
		float tw = 0.5 + 0.5 * sin(TIME * 1.5 + hash2(floor(q)) * 6.28);
		em = line_color.rgb * l * 0.41 * line_energy * (0.6 + 0.4 * tw);
		em += accent_color.rgb * smoothstep(0.3, 0.0, abs(edge_d - 0.05)) * line_energy;
		rough = 0.05;
	} else if (mode == 2) {
		vec2 cell = vec2(0.24, 0.24);
		vec2 q = p / cell;
		vec2 f = fract(q) - 0.5;
		float k = 0.18 + 0.14 * sin(p.y * 0.6);
		float dotm = 1.0 - smoothstep(k, k + 0.04, length(f));
		col = mix(base_color.rgb, line_color.rgb, dotm * 0.35);
		float speed = step(0.82, hash2(vec2(floor(p.x * 6.0), 0.0))) * smoothstep(0.6, 0.0, abs(fract(p.y * 0.15 + TIME * 0.6 + hash2(vec2(floor(p.x * 6.0), 1.0))) - 0.5));
		col = mix(col, vec3(1.0), speed * 0.28);
		col = mix(col, accent_color.rgb, smoothstep(0.08, 0.0, abs(edge_d - 0.04)));
		rough = 0.8;
		met = 0.0;
	} else if (mode == 3) {
		// чёрный лак, плиты с золотыми швами
		vec2 tile = abs(fract(p / vec2(1.6, 1.6)) - 0.5);
		float seam = smoothstep(0.012, 0.0, 0.5 - max(tile.x, tile.y));
		col = base_color.rgb * (0.85 + 0.3 * vn(p * 0.7));
		em += line_color.rgb * seam * 0.35 * line_energy;
		float chev = abs(fract(p.y * 0.5 + abs(p.x) * 0.5) - 0.5);
		em += line_color.rgb * smoothstep(0.02, 0.0, abs(chev - 0.25)) * 0.25 * line_energy * step(abs(p.x), 2.6);
		em += line_color.rgb * smoothstep(0.06, 0.0, abs(edge_d - 0.08)) * 0.9 * line_energy;
		float facet = 1.0 - smoothstep(0.0, 0.025, abs(chev - 0.17));
		em += line_color.rgb * facet * 0.21;
		rough = 0.27;
		met = 0.42;
	} else if (mode == 4) {
		// цех: бетон, стальные плиты со швами, жёлто-чёрная разметка у стен, пунктир по центру
		col = base_color.rgb * (0.82 + 0.22 * vn(p * 2.5) + 0.06 * vn(p * 11.0));
		vec2 plate = abs(fract(p / vec2(1.6, 2.4)) - 0.5);
		float seam = smoothstep(0.012, 0.0, 0.5 - max(plate.x * 1.0, plate.y));
		col *= 1.0 - seam * 0.45;
		float hz = step(2.78, abs(p.x)) * step(abs(p.x), 3.2);
		float diag = step(0.5, fract((p.y + abs(p.x)) * 2.2));
		col = mix(col, mix(vec3(0.07), line_color.rgb, diag), hz);
		float dash = step(abs(p.x), 0.035) * step(0.5, fract(p.y * 0.6));
		col = mix(col, line_color.rgb * 0.85, dash);
		em += line_color.rgb * dash * line_energy;
		float vent = step(0.83, fract(p.y * 3.0)) * step(2.42, abs(p.x)) * step(abs(p.x), 2.7);
		em += vec3(1.0, 0.19, 0.015) * vent * (0.42 + 0.14 * sin(TIME * 2.0));
		rough = 0.52;
		met = 0.48;
	}
	// Broad reflected light from the guide rails, without a reflection pass.
	if (mode < 2) {
		float falloff = max(0.0, 1.0 - abs(edge_d) * 0.75);
		em += mix(vec3(0.02,0.38,1.0), vec3(1.0,0.04,0.22), step(0.0,p.x)) * falloff * falloff * 0.22;
	}
	vec2 bd = p - ball_pos.xy;
	float bl = exp(-dot(bd, bd) * 3.0 / (ball_range * ball_range));
	em += ball_glow.rgb * ball_glow.a * bl;
	vec2 sd = bd - blob_offset;
	col *= 1.0 - blob * exp(-dot(sd, sd) * 22.0);
	float fd = length(p - flash_pos.xy) / flash_range;
	em += flash_glow.rgb * flash_glow.a * max(0.0, 1.0 - fd) * max(0.0, 1.0 - fd);
	col = mix(col, tint.rgb, tint.a);
	em += tint.rgb * tint.a * 0.6 + line_color.rgb * pulse;
	ALBEDO = col;
	EMISSION = em;
	ROUGHNESS = rough;
	METALLIC = met;
	ALPHA = alpha_v;
}
