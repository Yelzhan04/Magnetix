// Облики шаров: у каждого свой рисунок. BallLooks собирает шейдер из строки #define LOOK_<имя> и
// этого текста, поэтому компилируется только надетый облик, а не все сразу.
// Полюс всегда читается: ободок и малый знак N/S внизу шара светятся цветом полярности.
shader_type spatial;
render_mode blend_mix, cull_back, specular_schlick_ggx;

uniform vec4 core_color : source_color = vec4(1.0);
uniform vec4 glow_color : source_color = vec4(0.0, 0.85, 1.0, 1.0);
uniform vec4 pole_color : source_color = vec4(0.0, 0.9, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float alpha_mul = 1.0;
uniform float flash = 0.0;
uniform float hurt = 0.0;
uniform bool north = true;
uniform float surge = 0.0;

varying vec3 lp;
varying vec3 vp;   // то же направление в осях камеры: рисунок «лицом к игроку» не зависит от формы

void vertex() {
	lp = normalize(VERTEX);
	vp = mat3(MODELVIEW_MATRIX) * lp;
}

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	return 0.55 * vnoise(p) + 0.28 * vnoise(p * 2.07) + 0.14 * vnoise(p * 4.3);
}

mat3 rz(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(c, s, 0.0), vec3(-s, c, 0.0), vec3(0.0, 0.0, 1.0));
}

mat3 rx(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c));
}

vec3 hsv(float h) {
	return clamp(abs(fract(h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}

// мягкая «заливка»: 1 внутри (d < 0)
float fillm(float d) {
	return 1.0 - smoothstep(-0.02, 0.02, d);
}

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

void fragment() {
	float t = TIME;
	vec3 c1 = core_color.rgb;
	vec3 c2 = glow_color.rgb;
	vec3 pole = pole_color.rgb;
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - facing, 2.2);
	vec2 v = normalize(vp).xy;      // рисунок «лицом к игроку»
	vec3 p = rz(t * 0.5) * lp;      // рисунок, вращающийся с шаром
	float lon = atan(p.y, p.x) / 6.28318;
	float lat = asin(clamp(p.z, -1.0, 1.0)) / 1.5708;
	vec3 base = c1;                 // поверхность
	vec3 em = vec3(0.0);            // свечение
	float rough = 0.3;
	float met = 0.1;
	float rim = 1.0;                // сила ободка полюса
	float alphaout = 1.0;

#ifdef LOOK_skull
	base = c1 * (0.45 + 0.35 * facing);
	vec2 e = vec2(abs(v.x) - 0.33, v.y - 0.22);
	float eyes = fillm(length(e * vec2(1.0, 1.15)) - 0.2);
	float nose = fillm(max(abs(v.x) * 1.6 + v.y + 0.02, -v.y - 0.2) - 0.08) * step(v.y, 0.0);
	float teeth = step(v.y, -0.3) * step(-0.62, v.y) * step(abs(v.x), 0.42) * smoothstep(0.32, 0.4, abs(fract(v.x * 5.0) - 0.5));
	base = mix(base, vec3(0.01, 0.02, 0.05), max(max(eyes, nose), teeth));
	float scan = 0.6 + 0.4 * sin(v.y * 40.0 - t * 9.0);
	em = c2 * eyes * smoothstep(0.17, 0.05, length(e)) * 2.4 * (0.75 + 0.25 * sin(t * 5.0)) + c2 * nose * 0.4;
	em += (c1 * 0.05 + c2 * 0.10 * scan) * (1.0 - max(max(eyes, nose), teeth));
	float crack = 1.0 - smoothstep(0.0, 0.035, abs(v.x - 0.18 - 0.08 * sin(v.y * 19.0)));
	em += c2 * crack * step(0.45, v.y) * 1.2;
#endif
#ifdef LOOK_samurai
	base = vec3(0.03, 0.035, 0.09);
	vec2 q = vec2(lon * 14.0, lat * 5.0);
	vec2 id = floor(q);
	vec2 f = fract(q) - vec2(0.5, 0.0);
	float wave = min(abs(length(f) - 0.46), abs(length(f) - 0.28));        // сэйгайха — волны
	float ln = 1.0 - smoothstep(0.03, 0.08, wave);
	em = mix(c2, c1, step(0.5, fract(id.y * 0.5))) * ln * (0.8 + 0.3 * sin(t * 3.0 + id.x));
	float sun = fillm(length(v - vec2(0.0, 0.28)) - 0.3);
	em = mix(em, c1 * 1.25, sun);
	em *= 1.0 - 0.7 * sun * step(0.6, fract((v.y - t * 0.05) * 9.0)) * step(v.y, 0.28);
	rough = 0.18;
#endif
#ifdef LOOK_glitch
	float row = floor(lat * 9.0 + t * 2.0);
	float j = hash3(vec3(row, floor(t * 9.0), 1.0));
	float shift = (j > 0.6) ? (j - 0.8) * 0.5 : 0.0;
	vec2 g = vec2(lon * 12.0 + shift * 6.0, lat * 6.0);
	float r1 = step(0.55, hash3(vec3(floor(g), floor(t * 3.0))));
	float r2 = step(0.55, hash3(vec3(floor(g + vec2(0.22, 0.0)), floor(t * 3.0))));
	float r3 = step(0.55, hash3(vec3(floor(g - vec2(0.22, 0.0)), floor(t * 3.0))));
	base = vec3(0.03);
	em = vec3(r2, r1 * 0.9, r3) * vec3(1.0, 0.25, 0.8) + c2 * r1 * 0.35 + vec3(0.0, 0.9, 1.0) * r3 * 0.4;
	em *= 0.75 + 0.5 * step(0.92, j);
#endif
#ifdef LOOK_equalizer
	float n = 16.0;
	float b = floor(lon * n);
	float h = 0.2 + 0.75 * abs(sin(t * (2.0 + hash3(vec3(b, 1.0, 2.0)) * 4.0) + b * 1.7));
	float on = step(abs(lat), h * 0.8) * step(0.18, fract(lon * n)) * step(0.3, fract(lat * 9.0));
	base = vec3(0.02, 0.02, 0.05);
	em = mix(c1, c2, smoothstep(0.1, 0.75, abs(lat))) * on * 1.25;
#endif
#ifdef LOOK_globe
	vec2 g = abs(fract(vec2(lon * 12.0, lat * 5.0)) - 0.5);
	float wire = smoothstep(0.43, 0.49, max(g.x, g.y));
	float land = smoothstep(0.48, 0.53, fbm(p * 2.6 + 4.0));
	base = c1 * 0.4;
	em = c2 * (wire * 0.9 + land * (0.35 + 0.25 * step(0.5, fract(lat * 24.0 - t)))) + c1 * 0.5;
#endif
#ifdef LOOK_horizon
	base = vec3(0.0);
	float ringd = abs(length(v) - 0.72);
	float swirl = fbm(vec3(atan(v.y, v.x) * 1.5 + t * 0.9, length(v) * 5.0 - t * 1.4, 1.0));
	em = c2 * exp(-ringd * 13.0) * (1.0 + swirl * 1.6) + vec3(1.0, 0.95, 0.85) * exp(-ringd * 42.0) * 1.6;
	rim = 0.8;
	rough = 1.0;
#endif
#ifdef LOOK_frozen
	float n = fbm(p * 3.0);
	float crack = 1.0 - smoothstep(0.0, 0.035, abs(fbm(p * 2.2 + 9.0) - 0.48));
	base = mix(c2, c1, smoothstep(0.38, 0.6, n + abs(lat) * 0.35));
	em = base * 0.32 + c2 * crack * 0.9;
	float gl = step(0.985, hash3(floor(lp * 34.0))) * (0.5 + 0.5 * sin(t * 4.0 + lp.x * 40.0));
	em += vec3(gl) * 1.4;
	rough = 0.12;
#endif
#ifdef LOOK_spiral
	float r = length(v);
	float a = atan(v.y, v.x);
	float arms = pow(0.5 + 0.5 * cos(a * 2.0 + log(r + 0.06) * 5.5 + t * 1.3), 2.5);
	float dust = fbm(vec3(v * 6.0 + vec2(sin(t * 0.2), 0.0), t * 0.15));
	base = vec3(0.01, 0.0, 0.04);
	em = mix(c2, vec3(1.0, 0.45, 0.8), dust) * arms * (1.0 - r * 0.75) * 1.7 + c1 * exp(-r * r * 20.0) * 1.8;
	em += vec3(step(0.982, hash3(vec3(floor(v * 26.0), 2.0)))) * (0.5 + 0.5 * sin(t * 5.0 + v.x * 60.0));
#endif
#ifdef LOOK_solar
	float n = fbm(p * 3.2 + vec3(0.0, 0.0, t * 0.35));
	float gran = vnoise(p * 11.0 + t * 0.5);
	float spot = smoothstep(0.34, 0.27, fbm(p * 2.4 + 20.0));
	base = vec3(0.1, 0.03, 0.0);
	em = mix(c2, c1, smoothstep(0.32, 0.68, n * 0.75 + gran * 0.3)) * 1.15;
	em *= 1.0 - 0.72 * spot;
	em += c1 * pow(max(0.0, 1.0 - abs(n - 0.62) * 14.0), 2.0) * 0.6;
#endif
#ifdef LOOK_gasgiant
	float w = lat * 6.0 + 0.35 * sin(lon * 25.0 + t) * (0.3 + vnoise(p * 4.0));
	float bands = 0.5 + 0.5 * sin(w * 2.6);
	float eye = length(vec2(fract(lon + 0.2) - 0.5, (lat + 0.25) * 0.22));
	base = mix(c2, c1, bands);
	base = mix(base, vec3(0.85, 0.3, 0.15), smoothstep(0.075, 0.05, eye));
	em = base * 0.42;
	rough = 0.7;
#endif
#ifdef LOOK_bomb
	base = c1 * (0.7 + 0.5 * facing);
	float d1 = abs(length(v - vec2(0.0, 0.2)) - 0.34);
	em = c2 * (fillm(d1 - 0.035) + fillm(min(seg(v, vec2(-0.13, 0.36), vec2(-0.13, 0.26)), seg(v, vec2(0.13, 0.36), vec2(0.13, 0.26))) - 0.055)) * 0.9;
	em += c2 * fillm(abs(length(v - vec2(0.0, 0.2)) - 0.19) - 0.03) * step(v.y, 0.12) * 0.9;
	float tick = pow(max(0.0, sin(t * 6.0)), 6.0);
	em += vec3(1.0, 0.12, 0.05) * (0.12 + 0.35 * tick) * (0.4 + fres);
	em += vec3(1.0) * pow(max(0.0, dot(NORMAL, normalize(vec3(-0.5, 0.6, 0.6)))), 24.0) * 0.7;
	rough = 0.15;
#endif
#ifdef LOOK_googly
	base = c1 * 0.95;
	vec2 look = 0.17 * vec2(sin(t * 1.3) + 0.4 * sin(t * 3.7), cos(t * 1.7));
	float d = length(v - vec2(0.0, 0.14) - look);
	float veins = (1.0 - smoothstep(0.0, 0.03, abs(fbm(p * 3.0) - 0.5))) * smoothstep(0.35, 0.95, length(v));
	em = c1 * 0.42;
	em = mix(em, vec3(1.0, 0.2, 0.25), veins * 0.5);
	float iris = fillm(d - 0.34);
	em = mix(em, c2 * (0.55 + 0.45 * step(0.5, fract(atan(v.y - 0.14 - look.y, v.x - look.x) * 3.0))), iris);
	float pupil = fillm(d - 0.17);
	em = mix(em, vec3(0.0), pupil);
	base = mix(base, vec3(0.0), max(iris, pupil));
	em += vec3(fillm(length(v - vec2(-0.1, 0.27) - look) - 0.07));
	rough = 0.08;
#endif
#ifdef LOOK_gumball
	base = mix(c1, c2, smoothstep(-0.8, 0.8, lp.y + 0.2 * sin(lp.x * 6.0)));
	em = base * 0.36;
	float gl = pow(max(0.0, dot(NORMAL, normalize(vec3(-0.4, 0.55, 0.7)))), 40.0);
	em += vec3(gl) * 1.2 + vec3(0.5, 0.2, 0.4) * fres * 0.6;
	rough = 0.08;
#endif
#ifdef LOOK_halftone
	float shade = clamp(dot(NORMAL, normalize(vec3(-0.5, 0.6, 0.7))), 0.0, 1.0);
	vec2 s = mat2(vec2(0.707, 0.707), vec2(-0.707, 0.707)) * v * 9.0;
	float dots = fillm(length(fract(s) - 0.5) - 0.62 * (1.0 - shade));
	base = vec3(0.0);
	em = mix(c1, c2, dots) * 0.95;
	em = mix(em, vec3(0.03, 0.02, 0.06), smoothstep(0.3, 0.2, facing));
	rim = 0.5;
	rough = 1.0;
#endif
#ifdef LOOK_phantom
	float smoke = fbm(vec3(v * 3.0 + vec2(0.0, -t * 0.6), t * 0.3));
	base = c1 * 0.5;
	em = c2 * smoothstep(0.45, 0.8, smoke) * 0.55 + c2 * fres * 0.5;
	float bl = 1.0 - 0.92 * smoothstep(0.97, 1.0, sin(t * 1.1));
	vec2 e = vec2(abs(v.x) - 0.3, (v.y - 0.16 - abs(v.x) * 0.35) / bl);
	float eye = fillm(length(e * vec2(1.0, 1.7)) - 0.17);
	em = mix(em, vec3(1.0, 0.95, 0.6) * 1.7, eye);
	em *= 1.0 - eye * 0.95 * fillm(length(vec2((e.x + 0.03 * sin(t)) * 2.6, e.y)) - 0.1);
	rough = 0.9;
#endif
#ifdef LOOK_crystal
	float fac = hash3(floor(NORMAL * 3.2 + 7.0));
	base = mix(c2, c1, fac * 0.6);
	em = mix(c2 * 0.45, c1, pow(fac, 3.0)) * (0.55 + 0.25 * sin(t * 2.6)) + c1 * pow(facing, 8.0) * 0.35;
	em += vec3(step(0.97, hash3(floor(lp * 16.0 + floor(t * 3.0))))) * 0.9;
	rough = 0.03;
	met = 0.3;
#endif
#ifdef LOOK_brilliant
	float fac = hash3(floor(NORMAL * 4.0 + 3.0) + floor(VIEW * 3.0));
	float beat = pow(max(0.0, sin(t * 2.4)), 6.0);
	float band = pow(max(0.0, 1.0 - abs(lp.x + lp.y - 1.6 + mod(t * 1.3, 4.0)) * 5.0), 2.0);
	base = mix(c2, c1, fac);
	em = mix(c2 * 0.35, hsv(fac + facing), 0.3) * (0.5 + 0.7 * fac) + c1 * (beat * 0.55 + band * 1.1);
	met = 0.55;
	rough = 0.02;
#endif
#ifdef LOOK_enamel
	vec2 q = vec2(lon * 8.0, lat * 4.0);
	vec2 f = abs(fract(q) - 0.5);
	float net = smoothstep(0.045, 0.01, abs(f.x + f.y - 0.5));
	float dot1 = fillm(length(fract(q + 0.5) - 0.5) - 0.13);
	base = mix(c1, c2, max(net, dot1));
	met = mix(0.1, 1.0, max(net, dot1));
	rough = 0.12;
	em = mix(c1 * (0.5 + 0.4 * facing), c2 * 0.55, max(net, dot1)) + vec3(1.0, 0.25, 0.4) * fillm(length(fract(q) - 0.5) - 0.1) * 0.9;
#endif
#ifdef LOOK_clockwork
	base = c1;
	vec2 g1 = v - vec2(-0.2, 0.25);
	vec2 g2 = v - vec2(0.32, -0.02);
	float a1 = atan(g1.y, g1.x) + t * 1.4;
	float a2 = atan(g2.y, g2.x) - t * 2.1 + 0.2;
	float k1 = fillm(length(g1) - 0.4 - 0.05 * sign(sin(a1 * 12.0))) * (1.0 - fillm(length(g1) - 0.24)) + fillm(length(g1) - 0.09) + fillm(length(g1) - 0.26) * step(0.82, abs(cos(a1 * 1.5)));
	float k2 = fillm(length(g2) - 0.27 - 0.04 * sign(sin(a2 * 9.0))) * (1.0 - fillm(length(g2) - 0.14)) + fillm(length(g2) - 0.06);
	em = c1 * 0.5 + c2 * clamp(k1, 0.0, 1.0) * 0.75 + vec3(0.9, 0.55, 0.3) * clamp(k2, 0.0, 1.0) * (1.0 - clamp(k1, 0.0, 1.0)) * 0.8;
	met = 0.8;
	rough = 0.25;
	em += vec3(1.0) * pow(facing, 40.0) * 0.1;
#endif
#ifdef LOOK_sunburst
	vec2 q = v - vec2(0.0, -0.55);
	float a = atan(q.x, q.y);
	float rays = smoothstep(-0.12, 0.12, sin(a * 15.0));
	float arcs = smoothstep(0.045, 0.02, abs(fract(length(q) * 3.0) - 0.5));
	base = c1;
	em = c2 * max(rays * step(0.35, length(q)) * 0.75, arcs * 0.9) + c1 * 0.3;
	met = 0.7;
	rough = 0.2;
#endif
#ifdef LOOK_lava
	float n = fbm(p * 2.6 + vec3(0.0, 0.0, t * 0.12));
	float cr = 1.0 - smoothstep(0.0, 0.11, abs(n - 0.47));
	float hot = fbm(p * 5.0 - t * 0.4);
	base = vec3(0.05, 0.03, 0.03) * (0.6 + n);
	em = mix(c2, c1, cr * hot * 1.4) * cr * (1.1 + 0.4 * sin(t * 2.0 + n * 9.0)) + c2 * 0.08;
	rough = 0.9;
#endif
#ifdef LOOK_reactor
	float bub = 0.0;
	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		vec2 c = vec2(sin(fi * 2.4) * 0.55, fract(t * (0.25 + 0.06 * fi) + fi * 0.37) * 2.0 - 1.0);
		float rr = 0.09 + 0.03 * mod(fi, 3.0);
		bub = max(bub, smoothstep(0.035, 0.0, abs(length(v - c) - rr)));
	}
	float level = fillm(v.y - 0.3 - 0.06 * sin(v.x * 7.0 + t * 3.0));
	base = vec3(0.02, 0.05, 0.01);
	em = c2 * level * (0.45 + 0.35 * fbm(vec3(v * 3.0, t * 0.5))) + c1 * bub * level * 0.9 + c1 * smoothstep(0.05, 0.0, abs(v.y - 0.3 - 0.06 * sin(v.x * 7.0 + t * 3.0))) * 0.8;
	rough = 0.06;
#endif
#ifdef LOOK_nucleus
	float who = step(0.5, hash3(floor(floor(lp * 2.2) + 5.0)));
	base = mix(c1, vec3(0.2, 0.75, 0.35), who);
	em = base * (0.35 + 0.5 * pow(facing, 3.0)) + c2 * (0.25 + 0.35 * pow(max(0.0, sin(t * 4.0)), 4.0)) * fres * 2.0;
	rough = 0.2;
#endif
#ifdef LOOK_steel
	float br = vnoise(vec3(length(v) * 40.0, atan(v.y, v.x) * 2.0, 1.0));
	base = c1 * (0.55 + 0.35 * br);
	float hub = fillm(abs(length(v) - 0.62) - 0.05);
	em = c1 * 0.12 + c2 * hub * (0.7 + 0.3 * sin(t * 4.0));
	met = 0.95;
	rough = 0.28;
#endif
#ifdef LOOK_rivet
	float seam = smoothstep(0.05, 0.02, abs(fract(lon * 4.0) - 0.5) * 0.7) + smoothstep(0.05, 0.02, abs(lat));
	base = c1 * (0.5 + 0.3 * vnoise(p * 7.0));
	em = c1 * 0.1 + c2 * clamp(seam, 0.0, 1.0) * (0.55 + 0.2 * sin(t * 2.0));
	met = 0.9;
	rough = 0.42;
#endif
#ifdef LOOK_ghostorb
	float n = fbm(vec3(v * 2.6, t * 0.5) + vec3(0.0, -t * 0.4, 0.0));
	base = c1 * 0.1;
	em = c2 * (0.18 + fres * 1.2 + smoothstep(0.45, 0.75, n) * 0.6);
	float e = fillm(length(vec2(abs(v.x) - 0.2, v.y - 0.2) * vec2(1.0, 0.7)) - 0.075);
	em = mix(em, c1 * 1.5, e);
	alphaout = clamp(0.35 + fres * 0.9 + n * 0.35 + e, 0.0, 1.0);
	rough = 0.05;
#endif
#ifdef LOOK_disco
	vec2 g = vec2(lon * 20.0, lat * 8.0);
	float cell = hash3(vec3(floor(g), floor(t * 2.5)));
	vec2 f = abs(fract(g) - 0.5);
	float grout = smoothstep(0.42, 0.47, max(f.x, f.y));
	base = vec3(0.55) * (1.0 - grout);
	em = (vec3(0.10) + hsv(hash3(vec3(floor(g), 3.0))) * pow(cell, 5.0) * 1.7 + c1 * pow(cell, 22.0) * 2.0) * (1.0 - grout);
	met = 1.0;
	rough = 0.08;
#endif
#ifdef LOOK_storm
	float cl = fbm(p * 2.2 + vec3(t * 0.15, 0.0, 0.0));
	float fl = step(0.72, hash3(vec3(floor(t * 5.0), 1.0, 1.0)));
	float bolt = 1.0 - smoothstep(0.0, 0.04, abs(v.x + 0.35 * (vnoise(vec3(v.y * 5.0, floor(t * 5.0), 0.0)) - 0.5) - 0.3 * (hash3(vec3(floor(t * 5.0), 2.0, 1.0)) - 0.5)));
	base = mix(vec3(0.04, 0.05, 0.12), vec3(0.3, 0.34, 0.5), smoothstep(0.35, 0.7, cl));
	em = base * 0.55 + c2 * smoothstep(0.4, 0.7, cl) * (0.2 + 0.6 * fl) + c1 * bolt * fl * 1.8;
	rough = 0.08;
#endif
#ifdef LOOK_singularity
	float r = length(v);
	float a = atan(v.y, v.x);
	vec3 rb = hsv(a / 6.28318 + r * 0.7 - t * 0.25);
	float sw = pow(0.5 + 0.5 * sin(a * 5.0 + r * 16.0 - t * 5.0), 2.0);
	base = vec3(0.0);
	em = rb * smoothstep(0.24, 0.6, r) * (0.55 + 1.0 * sw) + vec3(1.0) * exp(-abs(r - 0.27) * 34.0) * 1.3;
	rim = 0.85;
#endif
#ifdef LOOK_eclipse
	float a = atan(v.y, v.x);
	float r = length(v);
	float ray = vnoise(vec3(cos(a) * 3.0, sin(a) * 3.0, t * 0.5));
	base = vec3(0.0);
	em = c2 * smoothstep(0.62, 1.0, r + 0.12 * ray) * 1.5;
	vec2 dia = v - 0.78 * vec2(cos(t * 0.5), sin(t * 0.5));
	em += vec3(1.0, 0.95, 0.85) * exp(-dot(dia, dia) * 55.0) * 3.0;
	em += vec3(0.02, 0.02, 0.05) * fbm(p * 4.0) * 2.0;
	rim = 0.7;
#endif
#ifdef LOOK_mainframe
	vec2 g = vec2(lon * 9.0, lat * 5.0);
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	float path = min(abs(f.x) + step(0.5, hash3(vec3(id, 1.0))) * 0.3, abs(f.y) + step(0.5, hash3(vec3(id, 4.0))) * 0.3);
	float ln = 1.0 - smoothstep(0.03, 0.08, path);
	float data = pow(fract(id.x * 0.31 + id.y * 0.17 + f.x + f.y - t * 0.9), 6.0);
	base = c1;
	em = c2 * ln * (0.35 + 1.5 * data) + vec3(1.0) * fillm(length(f) - 0.1) * data;
	float core = fillm(abs(max(abs(v.x), abs(v.y - 0.12)) - 0.3) - 0.03);
	em += c2 * core * (0.8 + 0.4 * sin(t * 6.0));
#endif
#ifdef LOOK_cosmoseye
	vec2 q = v - vec2(0.07 * sin(t * 0.8), 0.12 + 0.05 * cos(t));
	float r = length(q);
	float a = atan(q.y, q.x);
	float neb = fbm(vec3(cos(a) * 1.5, sin(a) * 1.5, r * 5.0 - t * 0.5));
	base = c1;
	em = mix(c2, vec3(0.2, 1.0, 0.85), neb) * smoothstep(0.62, 0.2, r) * (0.5 + 1.3 * pow(0.5 + 0.5 * sin(a * 18.0 + neb * 8.0), 2.0));
	float slit = fillm(length(q * vec2(3.4, 1.0)) - 0.36);
	em = mix(em, vec3(0.0), slit);
	em += vec3(step(0.98, hash3(vec3(floor(v * 24.0), 5.0)))) * max(slit, smoothstep(0.6, 0.75, r));
	em += c2 * exp(-abs(r - 0.6) * 30.0);
#endif
#ifdef LOOK_titan
	float shade = clamp(dot(NORMAL, normalize(vec3(-0.5, 0.6, 0.7))), 0.0, 1.0);
	base = vec3(0.0);
	em = mix(c2, c1, smoothstep(0.35, 0.4, shade));
	vec2 e = vec2(abs(v.x) - 0.26, v.y - 0.2);
	float eye = fillm(max(length(e * vec2(1.0, 1.3)) - 0.17, e.y - 0.05 - abs(v.x) * 0.25));
	em = mix(em, vec3(1.0), eye);
	em = mix(em, vec3(0.02), eye * fillm(length(e + vec2(0.05, 0.02)) - 0.07));
	float mouth = fillm(max(length((v - vec2(0.0, -0.08)) * vec2(1.0, 1.4)) - 0.3, v.y + 0.1));
	em = mix(em, vec3(0.02), mouth);
	em = mix(em, vec3(1.0), mouth * step(-0.18, v.y));
	em = mix(em, vec3(0.02, 0.0, 0.05), smoothstep(0.28, 0.18, facing));
	rough = 1.0;
	rim = 0.6;
#endif
#ifdef LOOK_emperor
	float fac = hash3(floor(NORMAL * 3.0 + 11.0));
	vec2 q = vec2(lon * 10.0, lat * 4.0);
	float fil = smoothstep(0.06, 0.02, abs(fract(q.y + 0.25 * sin(q.x * 6.28318)) - 0.5));
	float sweep = pow(max(0.0, 1.0 - abs(lp.x - lp.y + 1.8 - mod(t * 1.1, 4.5)) * 4.0), 2.0);
	base = mix(c2, c1, fac * 0.5);
	em = c2 * (0.3 + 0.3 * fac) + c1 * (fil * 0.55 + sweep * 1.4);
	em += vec3(1.0, 0.1, 0.3) * fillm(length(v - vec2(0.0, 0.2)) - 0.17) * (0.8 + 0.4 * sin(t * 3.0));
	met = 1.0;
	rough = 0.1;
#endif
#ifdef LOOK_furnace
	float slats = step(0.35, fract(v.y * 6.0));
	float win = fillm(max(abs(v.x) - 0.5, abs(v.y - 0.14) - 0.36));
	float fire = fbm(vec3(v.x * 4.0, v.y * 3.0 - t * 1.9, t * 0.4));
	base = vec3(0.10, 0.10, 0.12) * (0.7 + 0.6 * vnoise(p * 9.0));
	em = c2 * 0.05 + win * slats * mix(c2, c1, smoothstep(0.35, 0.7, fire + (0.3 - v.y) * 0.25)) * 1.5;
	em += c2 * fillm(abs(length(v) - 0.8) - 0.02) * (0.6 + 0.4 * sin(t * 5.0));
	met = 0.85;
	rough = 0.4;
#endif
#ifdef LOOK_magnetar
	vec3 ax = rx(0.5) * lp;
	float la = asin(clamp(ax.y, -1.0, 1.0)) / 1.5708;
	float field = 1.0 - smoothstep(0.03, 0.10, abs(fract(la * 5.0 - sign(la) * t * 0.8) - 0.5));
	float cap = smoothstep(0.62, 0.9, abs(la));
	base = vec3(0.02, 0.03, 0.08);
	vec3 half1 = mix(vec3(1.0, 0.14, 0.3), vec3(0.1, 0.8, 1.0), smoothstep(-0.08, 0.08, la));
	em = half1 * (0.25 + field * 0.9) + c1 * cap * (1.0 + 0.6 * sin(t * 12.0));
	em += c2 * pow(max(0.0, 1.0 - abs(la) * 9.0), 2.0) * (0.7 + 0.5 * sin(t * 7.0 + lon * 40.0));
#endif

	vec3 hurt_col = vec3(1.0, 0.15, 0.1);
	ALBEDO = mix(base, hurt_col, hurt * 0.6);
	METALLIC = met;
	ROUGHNESS = rough;
	em += pole * fres * 1.9 * rim;
	// знак полюса N/S — ниже рисунка, того же цвета, что ободок
	vec2 q0 = v - vec2(0.0, -0.52);
	float ap = length(q0);
	float disc = 1.0 - smoothstep(0.25, 0.28, ap);
	float bez = 1.0 - smoothstep(0.012, 0.04, abs(ap - 0.28));
	vec2 lb = q0 * vec2(2.1, 1.8);
	float letter;
	if (north) {
		letter = min(abs(abs(lb.x) - 0.195), abs(lb.y + lb.x * 1.32) * 0.6);
	} else {
		letter = min(min(abs(lb.y), abs(abs(lb.y) - 0.255)), abs(lb.x + 0.192 * sign(lb.y)));
	}
	float mask = (1.0 - smoothstep(0.045, 0.1, letter)) * (1.0 - smoothstep(0.0, 0.06, max(abs(lb.x) - 0.224, abs(lb.y) - 0.28)));
	ALBEDO = mix(ALBEDO, vec3(0.012, 0.02, 0.05), disc);
	em = mix(em, vec3(0.018, 0.027, 0.06) + vec3(mask), disc);
	em += pole * bez * 1.3;
	em += pole * surge * (1.0 - smoothstep(0.0, 0.16, abs(length(v) - (1.0 - surge)))) * 1.2;
	em += vec3(flash * 0.65) + hurt_col * hurt * 1.35;
	EMISSION = em * intensity;
#ifdef LOOK_ghostorb
	ALPHA = alpha_mul * max(alphaout, max(disc, bez));
#else
	ALPHA = alpha_mul;
#endif
}
