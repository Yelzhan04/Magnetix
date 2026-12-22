shader_type spatial;
render_mode blend_mix, cull_back, specular_schlick_ggx, skip_vertex_transform;
// Полотно INFINITE RUN: две половины дороги. Ширина, просвет развилки, повороты и дыры берутся
// из текстуры трассы, поэтому на стыках кусков нет швов. Рисунок зависит от мира:
// 0 неон, 1 квантовые соты, 2 поп-арт растр, 3 ар-деко мрамор, 4 цех.
#include "res://shaders/run_path.gdshaderinc"

uniform vec4 base_c[5] : source_color;
uniform vec4 line_c[5] : source_color;
uniform vec4 accent_c[5] : source_color;
uniform vec4 pole_n : source_color = vec4(0.1, 0.8, 1.0, 1.0);
uniform vec4 pole_s : source_color = vec4(1.0, 0.1, 0.25, 1.0);
uniform vec3 ball_pos = vec3(0.0, 0.0, -100.0);
uniform vec4 ball_glow : source_color = vec4(0.0);
uniform float ball_range = 2.6;
uniform float blob = 0.0;
uniform float blob_h = 0.0;
uniform vec3 flash_pos = vec3(0.0, 0.0, -100.0);
uniform vec4 flash_glow : source_color = vec4(0.0);
uniform float flash_range = 3.0;
uniform vec4 tint : source_color = vec4(0.0);
uniform float speed_k = 0.0;

varying vec3 wp;
varying vec2 road;        // x от оси без просвета, путь s
varying float half_w;
varying float gap_v;
varying float arm;
varying flat int part;    // 0 верх, 1 борт, 2 низ

void vertex() {
	// VERTEX: x — доля полуширины со знаком стороны, y — путь; UV — вынос наружу и высота
	vec3 v = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float inner = UV2.x;
	arm = UV2.y;
	part = int(COLOR.r * 4.0 + 0.5);
	RunFrame r = run_frame(v.y);
	float open = smoothstep(0.02, 0.35, r.gap);
	float out_x = UV.x * (inner > 0.5 ? open : 1.0);
	float z = UV.y * (inner > 0.5 ? open : 1.0);
	float x = arm * (r.gap + abs(v.x) * r.hw + out_x);
	z += arm < 0.0 ? r.lift.x : r.lift.y;
	vec3 w = r.origin + r.right * x + r.up * z + vec3(0.0, 0.0, run_rise(v.y));
	wp = w;
	road = vec2(arm * (abs(v.x) * r.hw + out_x), v.y);
	half_w = r.hw;
	gap_v = r.gap;
	vec3 n = r.right * NORMAL.x + r.fwd * NORMAL.y + r.up * NORMAL.z;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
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

void fragment() {
	float s = road.y;
	int cell = int(floor(s / RUN_STEP));
	vec4 meta = run_cell(cell, 2);
	vec4 look = run_cell(cell, 3);
	int mask = int(meta.w + 0.5);
	float n = meta.z;
	float across = road.x / RUN_LANE + n * 0.5;
	float lane = clamp(floor(across), 0.0, n - 1.0);
	float hole_glow = 0.0;
	if (mask > 0) {
		if (mask > 250) {
			discard;
		}
		if (((mask >> int(lane)) & 1) == 1 && part == 0) {
			discard;
		}
	}
	if (part == 0) {   // светящаяся кромка вокруг дыр: вдоль и поперёк
		float fx = fract(across);
		int near_lane = int(lane) + (fx < 0.5 ? -1 : 1);
		float side_d = (fx < 0.5 ? fx : 1.0 - fx) * RUN_LANE;
		if (near_lane >= 0 && near_lane < int(n) && ((mask >> near_lane) & 1) == 1) {
			hole_glow = 1.0 - smoothstep(0.0, 0.22, side_d);
		}
		float fs = fract(s / RUN_STEP);
		int m1 = int(run_cell(cell + 1, 2).w + 0.5);
		int m0 = int(run_cell(max(0, cell - 1), 2).w + 0.5);
		if (((m1 >> int(lane)) & 1) == 1) {
			hole_glow = max(hole_glow, fs);
		}
		if (((m0 >> int(lane)) & 1) == 1) {
			hole_glow = max(hole_glow, 1.0 - fs);
		}
	}

	// какой мир под этой точкой: смена идёт сотами, а не сразу
	int mode = int(look.x + 0.5);
	float seam = 0.0;
	if (look.y != look.x) {
		vec2 hc = floor(road * 1.15);
		float edge = look.z * 1.3 - 0.15 - hash2(hc) * 0.3 - 0.0;
		float pick = edge + (vn(road * 0.4) - 0.5) * 0.35 - 0.35;
		if (pick > 0.0) {
			mode = int(look.y + 0.5);
		}
		seam = 1.0 - smoothstep(0.0, 0.07, abs(pick));
	}
	vec3 base = base_c[mode].rgb;
	vec3 line = line_c[mode].rgb;
	vec3 accent = accent_c[mode].rgb;

	vec2 p = road;
	float ax = abs(p.x);
	float edge_d = half_w - ax;
	vec3 col = base;
	vec3 em = vec3(0.0);
	float rough = 0.3;
	float met = 0.5;
	float far = smoothstep(26.0, 70.0, s - ball_s);   // вдали мелкий рисунок гаснет, чтобы не рябил
	float detail = 1.0 - far;
	float bd2 = dot(wp - ball_pos, wp - ball_pos);
	float field = max(0.0, 1.0 - bd2 * 0.12);
	vec3 pole = p.x < 0.0 ? pole_n.rgb : pole_s.rgb;

	if (mode == 0) {
		float bus = abs(edge_d - 0.62 - 0.3 * clamp(abs(fract(s * 0.09) - 0.5) * 5.0 - 1.0, 0.0, 1.0));
		float trace = 1.0 - smoothstep(0.02, 0.06, min(bus, abs(bus - 0.16)));
		float impulse = pow(fract(s * 0.05 - TIME * 0.6), 6.0);
		float cuts = 1.0 - smoothstep(0.0, 0.05, abs(fract(s / 3.2) - 0.5) * 3.2);
		float glass = step(0.72, hash2(floor(p * vec2(1.05, 0.625))));
		em = pole * (trace * (0.25 + impulse * 1.3 + field) + 0.05);
		em += line * (cuts * 0.16 * detail + 0.05 + glass * 0.045 * detail);
		rough = 0.16;
		met = 0.65;
	} else if (mode == 1) {
		vec2 q = p * 0.95 + field * 0.2 * vec2(sin(s * 3.0 - TIME * 4.0), cos(s * 3.0));
		vec2 r = vec2(1.0, 1.732);
		vec2 a = mod(q, r) - r * 0.5;
		vec2 b = mod(q - r * 0.5, r) - r * 0.5;
		vec2 gv = dot(a, a) < dot(b, b) ? a : b;
		float hex = max(abs(gv.y) * 0.866 + abs(gv.x) * 0.5, abs(gv.x));
		float l = smoothstep(0.44, 0.5, hex);
		float tw = 0.5 + 0.5 * sin(TIME * 1.5 + hash2(floor(q - gv)) * 6.28);
		float wave = pow(0.5 + 0.5 * cos(s * 0.35 - TIME * 3.0), 8.0);
		em = line * l * (0.3 + 0.5 * tw * detail) + mix(line, accent, 0.5) * wave * 0.22;
		em += accent * (1.0 - smoothstep(0.0, 0.22, abs(edge_d - 0.2))) * 0.6;
		em += vec3(0.05, 0.03, 0.12);
		rough = 0.1;
	} else if (mode == 2) {
		vec2 q = p / 0.36;
		float dotm = 1.0 - smoothstep(0.2, 0.26, length(fract(q) - 0.5) + 0.08 * sin(s * 0.5));
		float band = step(0.5, fract(s / 26.0));
		col = mix(base, accent, band);
		col = mix(col, mix(line, base, band), dotm * 0.5 * detail);
		float slash = fract((s + ax * 0.8) / 13.0);
		col = mix(col, vec3(1.0, 0.95, 0.62), step(0.93, slash));
		col *= 1.0 - 0.75 * (step(0.915, slash) * step(slash, 0.93) + step(0.985, slash));
		col = mix(col, vec3(0.06, 0.04, 0.1), 1.0 - smoothstep(0.1, 0.13, edge_d));
		rough = 0.85;
		met = 0.0;
	} else if (mode == 3) {
		float marble = pow(1.0 - abs(vn(p * vec2(0.9, 0.35) + vn(p * 1.7)) * 2.0 - 1.0), 7.0);
		vec2 t = vec2(ax, mod(s, 9.0) - 1.0);
		float rad = length(t);
		float petal = abs(fract(atan(t.x, t.y + 0.001) * 3.2 + 0.5) - 0.5);
		float rays = (1.0 - smoothstep(0.03, 0.08, petal)) * smoothstep(0.7, 0.9, rad) * (1.0 - smoothstep(2.6, 2.7, rad)) * step(-0.05, t.y);
		float rim = min(abs(rad - 0.8), min(abs(rad - 2.7), abs(rad - 2.5)));
		float fan = (1.0 - smoothstep(0.015, 0.05, rim)) * step(-0.05, t.y);
		float border = 1.0 - smoothstep(0.02, 0.06, min(abs(edge_d - 0.3), abs(edge_d - 0.44)));
		float glint = 0.55 + 0.45 * cos(s * 0.4 - TIME * 2.0);
		col = base + vec3(0.09, 0.075, 0.06) * marble;
		em = line * (fan * 0.4 * detail + rays * 0.22 * detail + border * 0.8) * glint;
		em += vec3(0.05, 0.03, 0.015);
		rough = 0.18;
		met = 0.5;
	} else {
		col = base * (0.8 + 0.25 * vn(p * 1.6) + 0.08 * vn(p * 7.0) * detail);
		vec2 plate = abs(fract(p / vec2(1.9, 3.0) + vec2(0.5, 0.0)) - 0.5);
		col *= 1.0 - 0.5 * smoothstep(0.485, 0.497, max(plate.x, plate.y)) * detail;
		float bolt = length((plate - vec2(0.42, 0.45)) * vec2(1.9, 3.0));
		col += vec3(0.22) * step(bolt, 0.055) * detail;
		float hz = step(edge_d, 0.42) * step(0.06, edge_d);
		col = mix(col, mix(vec3(0.05), line, step(0.5, fract((s + ax) * 0.8))), hz);
		// лента конвейера по центру бежит навстречу
		float belt = step(ax, 0.62);
		col = mix(col, vec3(0.09, 0.09, 0.1) + 0.05 * step(0.5, fract(s * 1.2 + TIME * 1.4)), belt * 0.75);
		float vent = step(0.8, fract(s * 1.4)) * step(abs(edge_d - 0.75), 0.13);
		em += vec3(1.0, 0.25, 0.03) * vent * (0.6 + 0.2 * sin(TIME * 2.0));
		rough = 0.5;
		met = 0.45;
	}

	// разметка полос: одинаково читается во всех мирах
	if (part == 0) {
		float b = abs(fract(across + 0.5) - 0.5) * RUN_LANE;
		float inside = step(0.4, across) * step(across, n - 0.4);
		float dash = step(0.38, fract(s / 3.0));
		float mark = (1.0 - smoothstep(0.03, 0.06, b)) * dash * inside;
		vec3 mc = mode == 2 ? vec3(0.06, 0.04, 0.1) : line;
		col = mix(col, mc, mark * 0.85);
		if (mode != 2) {
			em += mc * mark * (0.55 + 0.5 * speed_k);
		}
		vec3 warn = mode == 2 ? vec3(1.0, 0.1, 0.25) : vec3(1.0, 0.42, 0.08);
		float hz = hole_glow * (0.75 + 0.25 * sin(TIME * 9.0));
		col = mix(col, warn, hz);
		em += warn * hz * 1.1;
	} else if (part == 1) {
		// борта — магнитные шины: слева N, справа S
		col = mode == 3 ? vec3(0.4, 0.26, 0.08) : base * 1.4;
		float run = 0.7 + 0.5 * pow(fract(s * 0.06 - TIME * 0.9), 4.0) + field * 0.6;
		em = pole * run * (mode == 2 ? 0.55 : 0.95);
	} else {
		col = base * 0.45;
		em = pole * 0.05 + line * 0.03;
	}
	em += (mix(line, accent, 0.5) + vec3(0.25)) * seam * 1.4;

	em += ball_glow.rgb * ball_glow.a * exp(-bd2 * 3.0 / (ball_range * ball_range));
	col *= 1.0 - blob * exp(-bd2 * 3.4);
	float fd = max(0.0, 1.0 - distance(wp, flash_pos) / flash_range);
	em += flash_glow.rgb * flash_glow.a * fd * fd;
	col = mix(col, tint.rgb, tint.a);
	em += tint.rgb * tint.a * 0.5;
	ALBEDO = col;
	EMISSION = em;
	ROUGHNESS = rough;
	METALLIC = met;
}
