shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Рекламные экраны INFINITE RUN: надпись из атласа, бегущий свет и смена картинки с помехами.
// UV — место на экране, UV2.x — со сдвигом какой картинки начинать. style: 0 неон, 1 голограмма,
// 2 комикс, 3 лампочки ар-деко, 4 табло цеха.

uniform sampler2D signs : filter_linear_mipmap, repeat_disable;
uniform vec4 ink : source_color = vec4(0.2, 0.87, 1.0, 1.0);
uniform vec4 back : source_color = vec4(0.02, 0.04, 0.12, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.25, 0.6, 1.0);
uniform int style = 0;
uniform float clock = 0.0;
uniform float energy = 0.0;
varying float shift;

float h(float x) {
	return fract(sin(x * 91.7) * 43758.5453);
}

float sign_at(vec2 uv, float n) {
	n = mod(n, 4.0);
	return texture(signs, vec2(uv.x, (clamp(uv.y, 0.01, 0.99) + n) * 0.25)).r;
}

void vertex() {
	shift = UV2.x;
}

void fragment() {
	vec2 uv = UV;
	float t = clock / 2.6 + shift;
	float turn = floor(t);
	float k = fract(t);
	// новая картинка въезжает полосами
	float strip = floor(uv.y * 8.0);
	float sw = smoothstep(0.0, 0.12, k - h(strip + turn) * 0.06);
	float glitch = (1.0 - sw) * (h(strip + floor(clock * 24.0)) - 0.5) * 0.3;
	float n = turn;
	n = mod(n, 2.0) < 0.5 ? 0.0 : 1.0 + mod(floor(n * 0.5), 3.0);   // название игры — через раз
	vec2 p = uv + vec2(glitch, 0.0);
	if (n > 2.5) {
		p.x = fract(p.x - clock * 0.35);
	}
	float a = sign_at(p, n) * sw;
	float glow = sign_at(p + vec2(0.006, 0.02), n) * 0.5 + sign_at(p - vec2(0.006, 0.02), n) * 0.5;
	float sweep = pow(1.0 - abs(fract(uv.x * 0.5 + uv.y * 0.15 - clock * 0.28) - 0.5) * 2.0, 8.0);
	vec3 col = back.rgb;
	if (style == 2) {
		float dots = step(length(fract(uv * vec2(44.0, 11.0)) - 0.5), 0.34);
		col = mix(back.rgb, back.rgb * 0.78, dots);
		col = mix(col, vec3(0.06, 0.04, 0.12), sign_at(p - vec2(0.008, 0.03), n));
		col = mix(col, ink.rgb, a);
	} else {
		float far = smoothstep(18.0, 50.0, -VERTEX.z);
		float led = style == 1 ? 0.8 + 0.2 * sin(uv.y * 90.0 + clock * 5.0) : 1.0 - 0.45 * step(0.36, abs(fract(uv.y * 26.0) - 0.5));
		led = mix(led, 0.85, far);
		float flick = style == 0 ? 0.88 + 0.12 * step(0.1, h(floor(clock * 14.0) + shift * 7.0)) : 1.0;
		vec3 word = mix(ink.rgb, hot.rgb, smoothstep(0.2, 0.8, uv.x + 0.15 * sin(clock + uv.y * 3.0)));
		col += word * (a * (1.05 + sweep) + glow * 0.22) * led * flick * (1.0 + energy * 0.6);
		if (style == 3) {   // бегущие лампочки по рамке
			vec2 b = abs(uv - 0.5) * 2.0;
			float rim = step(0.93, max(b.x, b.y * 0.98 - 0.06));
			float bulb = step(0.35, fract((uv.x * 26.0 + uv.y * 7.0) - clock * 2.0));
			col += ink.rgb * rim * bulb;
		} else if (style == 4) {
			float bar = step(uv.y, 0.07) + step(0.93, uv.y);
			col += hot.rgb * bar * step(0.5, fract(uv.x * 14.0 + clock));
		}
	}
	ALBEDO = col * 0.6 * (1.0 - 0.75 * smoothstep(55.0, 104.0, -VERTEX.z));
}
