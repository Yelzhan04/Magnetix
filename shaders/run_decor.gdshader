shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform;
// Окружение INFINITE RUN: те же кварталы миров, что в уровнях (DistrictMesh), но стоят вдоль
// изгибающейся трассы: видеокарта ставит каждую вершину по кривой, отодвигая от края дороги.
#include "res://shaders/run_path.gdshaderinc"

uniform vec3 field_pos = vec3(0.0, -100.0, 0.0);
uniform vec4 charge : source_color;
uniform float clock = 0.0;
uniform int city_type = 0;
uniform vec4 haze : source_color = vec4(0.02, 0.04, 0.1, 1.0);
varying vec3 pos;
varying float windows;
varying float plane;
varying float dist_s;

void vertex() {
	float mode = UV2.x;
	float t = clock;
	float phase = MODEL_MATRIX[3].y + UV.y;
	float lamp = UV2.y;
	windows = 0.0;
	if (mode == 1.0 || mode == 7.0) {
		float a = t * (mode == 1.0 ? 1.0 : -1.0) * (city_type == 4 ? 2.3 : 0.54);
		mat2 m = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		VERTEX.xy = UV + m * (VERTEX.xy - UV);
		NORMAL.xy = m * NORMAL.xy;
	} else if (mode == 2.0) {
		VERTEX.z += 0.34 * sin(phase + t * 1.72);
		VERTEX.y += 0.13 * cos(t + phase);
	} else if (mode == 3.0) {
		lamp *= 0.73 + 0.27 * sin(5.0 * t + phase);
		if (city_type == 2) {
			VERTEX.z += 0.12 * sin(phase + t * 4.0);
		}
	} else if (mode == 4.0) {
		VERTEX.y += mod(t * 4.5 * sign(VERTEX.x) + phase * 0.34, 14.0) - 7.0;
	} else if (mode == 5.0) {
		VERTEX.z += 0.55 * sin(phase + t * 3.1);
	} else if (mode == 6.0) {
		float k = fract(floor((VERTEX.z + 0.02) * 4.0) * 0.2 + t * 0.72 + MODEL_MATRIX[3].y * 0.21);
		VERTEX.xy = UV + (VERTEX.xy - UV) * max(0.001, sin(k * 3.14159));
		VERTEX.z = 0.1 + k * 1.95;
		VERTEX.x += 0.23 * sin(k * 5.0);
	} else if (mode == 8.0) {
		windows = 1.0;
	}
	vec3 v = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 nn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	pos = v;
	plane = abs(nn.y);
	RunFrame r = run_frame(v.y);
	float side = sign(v.x);
	float x = v.x + side * (r.hw + r.gap - 2.6);
	vec3 w = r.origin + r.flat_right * x + vec3(0.0, 0.0, v.z + run_rise(v.y) * 1.3);
	dist_s = v.y - ball_s;
	float power = max(0.0, 1.0 - abs(dist_s) * 0.2);
	float diffuse = max(0.0, dot(nn, normalize(vec3(-0.38 * side, -0.62, 0.68))));
	float k = city_type == 2 ? 0.46 + step(0.5, diffuse) * 0.35 : 0.29 + 0.64 * diffuse;
	float gleam = 0.5 + 0.5 * sin(v.x * 3.3 + v.y * 1.6 + t * 0.7);
	if (city_type == 3 || city_type == 4) {
		k += 0.4 * pow(gleam, 6.0) * diffuse;
	}
	COLOR.rgb = COLOR.rgb * (k + lamp * 0.9) + charge.rgb * power * (0.05 + lamp * 0.25);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * nn);
}

void fragment() {
	vec3 col = COLOR.rgb;
	if (windows > 0.5) {
		vec2 grid = vec2((plane > 0.5 ? pos.x : pos.y) * 3.0, pos.z * 2.6);
		vec2 cell = fract(grid);
		float lit = step(0.37, fract(dot(floor(grid), vec2(0.618, 0.37)) + 0.13 * sin(clock)));
		col += vec3(0.12, 0.39, 0.78) * lit * step(0.3, cell.x) * step(0.5, cell.y) * (1.0 - smoothstep(30.0, 70.0, dist_s));
	}
	col *= mix(0.38, 1.0, smoothstep(-5.0, 1.0, pos.z));
	ALBEDO = mix(col, haze.rgb, smoothstep(35.0, 104.0, dist_s) * haze.a);
}
