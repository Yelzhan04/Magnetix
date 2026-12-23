shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform;
// Окружение INFINITE RUN: те же кварталы миров, что в уровнях (DistrictMesh), но стоят вдоль
// изгибающейся трассы: видеокарта ставит каждую вершину по кривой, отодвигая от края дороги.
#include "res://shaders/run_path.gdshaderinc"
#include "res://shaders/calm.gdshaderinc"

uniform vec3 field_pos = vec3(0.0, -100.0, 0.0);
uniform vec4 charge : source_color;
uniform float clock = 0.0;
uniform int city_type = 0;
uniform float stretch = 1.55;      // во сколько раз сцена вытягивает кварталы по высоте
uniform float energy = 0.0;        // 0..1 — редкое событие: всё светится ярче и движется быстрее
uniform float warp = 0.0;          // 0..1 — квантовый сдвиг: пространство у обочин плывёт
uniform float pulse_s = -100.0;    // волна света от отметки 500 м
uniform float flip_s = -100.0;     // волна цвета полюса, бежит вперёд от шара
uniform float front_s = 1e9;       // новый мир за порталом: дома встают там, где волна света уже прошла
uniform vec4 glow_tint : source_color = vec4(1.0);
uniform vec4 haze : source_color = vec4(0.02, 0.04, 0.1, 1.0);
varying vec3 pos;
varying float windows;
varying float plane;
varying float dist_s;
varying flat float screen;   // номер рисунка экрана, −1 — не экран
varying vec2 cell_uv;
varying float shine;

float hash1(float x) {
	return fract(sin(x * 91.7) * 43758.5453);
}


vec2 rot(vec2 p, float a) {
	return vec2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a));
}

void vertex() {
	float mode = UV2.x;
	float t = clock;
	float phase = MODEL_MATRIX[3].y + UV.y;
	float lamp = UV2.y;
	windows = 0.0;
	screen = -1.0;
	cell_uv = vec2(0.0);
	vec3 pv = CUSTOM0.xyz;
	float q = CUSTOM0.w;
	float own = MODEL_MATRIX[3].y * 0.061;   // куски одного вида не движутся в такт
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
	} else if (mode == 10.0) {
		VERTEX.xz = pv.xz + rot(VERTEX.xz - pv.xz, t * q);
		NORMAL.xz = rot(NORMAL.xz, t * q);
	} else if (mode == 11.0) {
		VERTEX.xz = pv.xz + rot(VERTEX.xz - pv.xz, q * sin(t * 1.9 + own * 6.0));
	} else if (mode == 12.0) {
		float k = fract(t * 0.24 + q + own);
		VERTEX = pv + (VERTEX - pv) * (0.5 + 2.0 * k) * smoothstep(0.0, 0.12, k) * smoothstep(1.0, 0.6, k);
		VERTEX.z += k * 3.6;
		VERTEX.x += k * 0.5 * sin(t * 0.7 + q * 9.0);
	} else if (mode == 13.0) {
		float k = fract(t * (1.1 + 0.3 * energy) + q + own * 3.0);
		float a = hash1(q * 7.0 + 1.0) * 6.28;
		float far = 0.9 + 1.5 * hash1(q * 3.0 + 2.0);
		VERTEX = pv + (VERTEX - pv) * (1.0 - k) * (1.0 + energy);
		VERTEX += vec3(cos(a) * far * k, sin(a) * far * k * 0.6, (2.6 + far) * k - 5.0 * k * k);
	} else if (mode == 14.0) {
		float y = mod(VERTEX.y - 0.0 + t * q, 16.0);
		VERTEX.z *= smoothstep(0.0, 0.4, min(y, 16.0 - y));
		VERTEX.y = y;
	} else if (mode == 15.0) {
		screen = q;
		cell_uv = VERTEX.xz - pv.xz;
	} else if (mode == 16.0) {
		float k = fract(t * (0.42 + 0.4 * energy) + q + own);
		float size = smoothstep(0.0, 0.1, k) * (1.0 + 0.35 * sin(k * 26.0) * exp(-k * 9.0)) * smoothstep(0.86, 0.72, k);
		VERTEX = pv + (VERTEX - pv) * max(0.001, size);
	} else if (mode == 17.0) {
		VERTEX.xy = pv.xy + rot(VERTEX.xy - pv.xy, t * q);
		VERTEX.z += 0.25 * sin(t * 1.3 + VERTEX.x);
	} else if (mode == 18.0) {
		lamp *= 0.12 + step(0.72, fract(t * 0.8 + q + own * 2.0));
	} else if (mode == 19.0) {
		float k = fract(t * (0.5 + 0.35 * energy) + q + own);
		VERTEX.z += 1.55 * smoothstep(0.12, 0.7, k) * (1.0 - smoothstep(0.92, 0.985, k));
	}
	if (mode >= 9.0) {
		VERTEX.z /= stretch;
	}
	vec3 v = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 nn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	pos = v;
	plane = abs(nn.y);
	RunFrame r = run_frame(v.y);
	float side = sign(v.x);
	float x = v.x + side * (r.hw + r.gap - 2.6);
	float grow = clamp((front_s - v.y) / 26.0, 0.0, 1.0);
	if (grow < 1.0) {   // каждый мир появляется по-своему
		float g = grow * grow * (3.0 - 2.0 * grow);
		if (city_type == 0) {          // неон: растут от земли этажами, верхний край горит
			float top = g * 30.0;
			lamp += (1.0 - smoothstep(0.0, 1.2, abs(v.z - top))) * 1.2 + step(top, v.z) * 0.8;
			v.z = min(v.z, top);
		} else if (city_type == 1) {   // квант: пространство сжимается к дороге
			x += side * (1.0 - g) * 26.0;
			v.z *= 0.35 + 0.65 * g;
		} else if (city_type == 2) {   // комикс: выпрыгивают, как в книжке-раскладушке
			v.z *= g * (1.0 + 0.45 * sin(grow * 9.0) * (1.0 - grow));
		} else if (city_type == 3) {   // золото: поднимаются ярусами
			float step_k = (floor(grow * 5.0) + smoothstep(0.35, 1.0, fract(grow * 5.0))) / 5.0;
			v.z -= (1.0 - step_k) * 24.0;
		} else {                       // завод: секции съезжаются с двух сторон, верхние позже
			float late = clamp(grow * 1.7 - clamp(v.z * 0.05, 0.0, 0.7), 0.0, 1.0);
			x += side * (1.0 - late * late * (3.0 - 2.0 * late)) * 22.0;
		}
	}
	vec3 w = r.origin + r.flat_right * x + vec3(0.0, 0.0, v.z + run_rise(v.y) * 1.3);
	dist_s = v.y - ball_s;
	if (grow <= 0.0) {   // ещё не появился: треугольники схлопнуты в точку под дорогой
		w = r.origin - vec3(0.0, 0.0, 30.0);
	}
	if (warp > 0.0) {
		float d = max(0.0, abs(x) - r.hw - 1.0);
		w += r.flat_right * side * warp * d * 0.22 * sin(v.y * 0.22 - t * 3.2 + v.z * 0.3);
		w.z += warp * min(d, 5.0) * 0.34 * sin(v.y * 0.17 + t * 2.6 + side);
	}
	float wave = v.y - pulse_s;
	lamp += exp(-wave * wave * 0.03) * 0.9 * step(0.05, lamp);
	float power = max(0.0, 1.0 - abs(dist_s) * 0.2);
	float diffuse = max(0.0, dot(nn, normalize(vec3(-0.38 * side, -0.62, 0.68))));
	float k = city_type == 2 ? 0.46 + step(0.5, diffuse) * 0.35 : 0.29 + 0.64 * diffuse;
	float gleam = 0.5 + 0.5 * sin(v.x * 3.3 + v.y * 1.6 + t * 0.7);
	if (city_type == 3 || city_type == 4) {
		k += 0.4 * pow(gleam, 6.0) * diffuse;
	}
	// отблеск неба и огней дороги на гранях: металл и стекло живее, чем просто цвет
	vec3 eye = normalize(CAMERA_POSITION_WORLD - w);
	shine = city_type == 2 ? 0.0 : pow(1.0 - abs(dot(nn, eye)), 3.0) * (0.35 + 0.65 * gleam);
	lamp *= 1.0 + energy * (city_type == 1 ? 0.15 : 0.7) * (1.0 + 0.6 * sin(t * 7.0 - v.y * 0.4));
	COLOR.rgb = COLOR.rgb * (k + lamp * 0.9) + glow_tint.rgb * energy * 0.10 * max(0.0, nn.z) + charge.rgb * (power * (0.05 + lamp * 0.25)
			+ exp(-(v.y - flip_s) * (v.y - flip_s) * 0.02) * (0.08 + lamp * 0.35));
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * nn);
}

// Рисунки экранов: бегущие шевроны, эквалайзер, радар, волна, созвездие. Собраны из точек, как табло.
float picture(vec2 p, float id) {
	vec2 g = floor(p * 11.0) / 11.0;
	float t = clock;
	if (id < 0.5) {
		return step(0.5, fract(g.y * 0.9 - abs(g.x) * 0.9 - t * 0.9));
	} else if (id < 1.5) {
		float bar = floor(g.x * 5.0);
		return step(g.y + 1.45, 2.9 * (0.25 + 0.6 * abs(sin(t * (1.5 + hash1(bar)) + bar * 1.7))));
	} else if (id < 2.5) {
		float r = length(g);
		return max(1.0 - smoothstep(0.0, 0.08, abs(fract(r * 1.2 - t * 0.5) - 0.5)), step(r, 0.2));
	} else if (id < 3.5) {
		return 1.0 - smoothstep(0.08, 0.16, abs(g.y - 0.36 * sin(g.x * 3.6 + t * 3.0) * sin(t * 0.8 + g.x)));
	}
	return step(0.8, hash1(dot(floor(p * 5.0), vec2(1.3, 7.7)) + floor(t * 2.0) * 0.17));
}

void fragment() {
	vec3 col = COLOR.rgb;
	if (screen > -0.5) {
		vec2 led = abs(fract(cell_uv * 11.0) - 0.5);
		float far = smoothstep(18.0, 45.0, dist_s);
		float dots = mix(1.0 - smoothstep(0.3, 0.46, max(led.x, led.y)), 0.8, far);
		float on = picture(cell_uv, screen);
		float blink = 0.9 + 0.1 * step(0.08, fract(clock * 0.37 + screen * 0.3));
		col = COLOR.rgb * (0.10 + on * 0.85) * dots * blink + COLOR.rgb * 0.08;
	}
	col += (glow_tint.rgb * 0.5 + 0.15) * shine * 0.35;
	if (windows > 0.5) {
		vec2 grid = vec2((plane > 0.5 ? pos.x : pos.y) * 3.0, pos.z * 2.6);
		vec2 cell = fract(grid);
		float lit = step(0.37, fract(dot(floor(grid), vec2(0.618, 0.37)) + 0.13 * sin(clock)));
		col += vec3(0.12, 0.39, 0.78) * lit * step(0.3, cell.x) * step(0.5, cell.y) * (1.0 - smoothstep(30.0, 70.0, dist_s));
	}
	col *= mix(0.38, 1.0, smoothstep(-5.0, 1.0, pos.z));
	col = calm(col, city_type, city_type == 2 ? 0.8 : 1.0);
	ALBEDO = mix(col, haze.rgb, smoothstep(35.0, 104.0, dist_s) * haze.a);
}
