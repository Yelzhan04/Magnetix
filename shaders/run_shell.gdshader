shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
// Оболочка шара в INFINITE RUN. kind: 0 щит — прозрачные соты, 1 неуязвимость — яркая пульсация,
// 2 перегрузка — бегущие молнии. От удара оболочка проминается, и по ней идёт волна.

uniform vec4 col : source_color = vec4(0.35, 0.84, 1.0, 1.0);
uniform int kind = 0;
uniform float clock = 0.0;
uniform float power = 1.0;
uniform vec3 hit_dir = vec3(0.0, 1.0, 0.0);
uniform float hit = 0.0;
varying vec3 lp;

float h2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	vec3 n = normalize(VERTEX);
	lp = n;
	float d = max(0.0, dot(n, hit_dir));
	float dent = d * d * hit * 0.42;
	float ripple = 0.05 * hit * sin(acos(clamp(dot(n, hit_dir), -1.0, 1.0)) * 9.0 - clock * 26.0);
	float breath = kind == 1 ? 0.07 * sin(clock * 9.0) : 0.02 * sin(clock * 5.0 + n.z * 4.0);
	VERTEX *= 1.0 - dent + ripple + breath;
}

void fragment() {
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	float a = rim * 0.95;
	if (kind == 0) {
		vec2 q = vec2(atan(lp.x, lp.y) * 3.0 + clock * 0.5, lp.z * 4.6);
		vec2 r = vec2(1.0, 1.732);
		vec2 u = mod(q, r) - r * 0.5;
		vec2 v = mod(q - r * 0.5, r) - r * 0.5;
		vec2 g = abs(dot(u, u) < dot(v, v) ? u : v);
		float cell = smoothstep(0.42, 0.5, max(g.y * 0.866 + g.x * 0.5, g.x));
		float sweep = pow(0.5 + 0.5 * sin(lp.z * 5.0 - clock * 3.4), 8.0);
		a += cell * (0.16 + 0.55 * sweep) + 0.03;
	} else if (kind == 1) {
		float beat = 0.55 + 0.45 * sin(clock * 9.0);
		float bands = smoothstep(0.55, 1.0, sin(lp.z * 14.0 + clock * 8.0));
		a = a * (0.8 + beat) + bands * 0.35 * beat + 0.16 * beat;
	} else {
		float bolt = h2(floor(vec2(lp.z * 9.0, clock * 18.0)));
		float vein = 1.0 - smoothstep(0.0, 0.12, abs(fract(atan(lp.x, lp.y) * 0.9 + bolt * 0.6) - 0.5));
		a += vein * 0.7;
	}
	ALBEDO = mix(col.rgb, vec3(1.0), clamp(rim * 0.35 + hit * 0.5, 0.0, 0.8)) * (a + hit * 0.35) * power;
}
