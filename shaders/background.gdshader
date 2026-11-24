shader_type canvas_item;
// Фон трассы. mode: 0 — туманность (+звёзды, планета), 1 — поп-арт (растровые точки, лучи),
// 2 — ар-деко (веер лучей, дуги), 3 — конструктор (опорная пластина с «пупырками»).
// scroll — смещение камеры (из Background.gd) для параллакса.

uniform int mode = 0;
uniform vec4 top_color : source_color = vec4(0.05, 0.04, 0.14, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.02, 0.05, 0.10, 1.0);
uniform vec4 haze_a : source_color = vec4(0.10, 0.35, 0.90, 1.0);
uniform vec4 haze_b : source_color = vec4(0.85, 0.15, 0.45, 1.0);
uniform float haze_strength = 0.16;
uniform float vignette = 0.55;
uniform float stars = 0.0;
uniform float planet = 0.0;
uniform float scroll = 0.0;
uniform float aspect = 0.5625;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 3; i++) { v += a * vnoise(p); p *= 2.03; a *= 0.5; }
	return v;
}

vec3 nebula(vec2 uv) {
	vec3 col = mix(top_color.rgb, bottom_color.rgb, uv.y);
	vec2 p = vec2(uv.x / aspect, uv.y) * 2.2 + vec2(0.0, scroll * 0.00035);
	float t = TIME * 0.03;
	float n1 = fbm(p + vec2(t, 0.0));
	float n2 = fbm(p * 1.3 + vec2(-t, 4.0));
	col += haze_a.rgb * smoothstep(0.45, 0.85, n1) * haze_strength;
	col += haze_b.rgb * smoothstep(0.5, 0.9, n2) * haze_strength * 0.8;
	if (stars > 0.0) {
		vec2 sp = vec2(uv.x * 90.0, uv.y * 90.0 / aspect + scroll * 0.02);
		vec2 cell = floor(sp);
		float h = hash(cell);
		vec2 o = vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5;
		float d = length(fract(sp) - 0.5 - o * 0.6);
		float tw = 0.5 + 0.5 * sin(TIME * (1.0 + h * 3.0) + h * 30.0);
		col += vec3(0.9, 0.95, 1.0) * smoothstep(0.09, 0.0, d) * step(0.86, h) * tw * stars;
	}
	if (planet > 0.0) {
		vec2 c = vec2((uv.x - 0.74) * aspect, uv.y - 0.22 - scroll * 0.00001);
		float r = length(c);
		float body = smoothstep(0.095, 0.09, r);
		float rim = smoothstep(0.13, 0.09, r) - body;
		float bands = 0.5 + 0.5 * sin((c.y + c.x * 0.3) * 120.0);
		float shade = smoothstep(0.17, 0.0, length(c - vec2(-0.045, -0.04)));
		col = mix(col, mix(vec3(0.04, 0.02, 0.09), haze_b.rgb * (0.75 + 0.15 * bands), shade * 0.85), body * planet);
		col += haze_a.rgb * rim * 0.45 * planet;
	}
	return col;
}

vec3 popart(vec2 uv) {
	vec3 col = mix(top_color.rgb, bottom_color.rgb, uv.y);
	// Лучи из центра-верха
	vec2 c = vec2(uv.x - 0.5, (uv.y - 0.15) / aspect * 0.5625);
	float a = atan(c.y, c.x) + TIME * 0.05;
	float rays = step(0.5, fract(a * 16.0 / 6.2831));
	col = mix(col, col * 1.08 + 0.04, rays * 0.6);
	// Растровые точки, размер растёт книзу
	vec2 g = vec2(uv.x / aspect * 0.5625 * 46.0, uv.y * 46.0 + scroll * 0.03);
	vec2 f = fract(g) - 0.5;
	float rad = mix(0.12, 0.38, uv.y);
	float dotm = smoothstep(rad, rad - 0.05, length(f));
	col = mix(col, haze_b.rgb, dotm * haze_strength);
	return col;
}

vec3 artdeco(vec2 uv) {
	vec3 col = mix(top_color.rgb, bottom_color.rgb, uv.y);
	vec2 c = vec2((uv.x - 0.5) * aspect / 0.5625, uv.y - 1.05);
	float r = length(c);
	float a = atan(c.y, c.x);
	// Веер солнечных лучей снизу
	float ray = step(0.55, fract(a * 22.0 / 6.2831));
	col += haze_a.rgb * ray * 0.06 * smoothstep(1.3, 0.2, r);
	// Концентрические дуги
	float arcs = smoothstep(0.006, 0.0, abs(fract(r * 6.0 - TIME * 0.05) - 0.5) - 0.49);
	col += haze_a.rgb * arcs * 0.12 * smoothstep(1.4, 0.3, r);
	// Мягкое сияние
	col += haze_b.rgb * smoothstep(0.9, 0.0, r) * haze_strength;
	return col;
}

vec3 baseplate(vec2 uv) {
	float y = uv.y;
	vec3 plate = haze_a.rgb;
	vec2 g = vec2(uv.x / aspect * 0.5625 * 18.0, uv.y * 18.0 + scroll * 0.025);
	vec2 f = fract(g) - 0.5;
	float d = length(f);
	float stud = smoothstep(0.3, 0.28, d);
	float shade = clamp(dot(f, vec2(-0.7, -0.7)) * 2.0 + 0.5, 0.0, 1.0);
	vec3 col = plate;
	col = mix(col, plate * 0.82, smoothstep(0.34, 0.3, length(f - vec2(0.04, 0.05))));
	col = mix(col, mix(plate * 0.92, plate * 1.18, shade), stud);
	return col;
}

void fragment() {
	vec2 uv = UV;
	vec3 col;
	if (mode == 1) col = popart(uv);
	else if (mode == 2) col = artdeco(uv);
	else if (mode == 3) col = baseplate(uv);
	else col = nebula(uv);
	vec2 c = uv - 0.5;
	col *= 1.0 - vignette * dot(c * vec2(1.3, 1.0), c * vec2(1.3, 1.0)) * 1.6;
	COLOR = vec4(col, 1.0);
}
