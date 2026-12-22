shader_type canvas_item;
// Поражение в INFINITE RUN: у каждого мира своя картинка. k идёт 0..1 за секунду, пока время замедлено.
// style: 0 неон — сбой сигнала, 1 квантовый — волны схлопывания, 2 комикс — взрыв-звезда,
// 3 ар-деко — золотой веер, 4 цех — аварийные створки.

uniform int style = 0;
uniform float k = 0.0;
uniform vec2 at = vec2(0.5, 0.6);
uniform float aspect = 0.5625;
uniform vec4 main_c : source_color = vec4(0.2, 0.87, 1.0, 1.0);
uniform vec4 hot_c : source_color = vec4(1.0, 0.25, 0.55, 1.0);

float h1(float x) {
	return fract(sin(x * 91.7) * 43758.5453);
}

void fragment() {
	vec2 q = (UV - at) * vec2(aspect, 1.0);
	float r = length(q);
	float ang = atan(q.y, q.x);
	vec3 c = main_c.rgb;
	float a = 0.0;
	float out_k = smoothstep(1.0, 0.7, k);
	if (style == 0) {
		float row = floor(UV.y * 46.0);
		float tick = floor(k * 26.0);
		float on = step(0.72, h1(row * 1.3 + tick * 7.1));
		float x0 = h1(row + tick * 3.0);
		float len = 0.15 + 0.6 * h1(row * 2.0 + tick);
		a = on * step(x0 - 0.2, UV.x) * step(UV.x, x0 - 0.2 + len) * 0.55;
		c = mix(main_c.rgb, hot_c.rgb, step(0.5, h1(row * 5.0 + tick)));
		a += 0.12 * step(0.5, fract(UV.y * 240.0));
		a *= out_k;
	} else if (style == 1) {
		float wave = r * 5.0 + k * 4.0;
		float ring = pow(0.5 + 0.5 * cos(wave * 6.28), 6.0);
		a = ring * smoothstep(1.3 - k, 0.2, abs(r - (1.0 - k) * 0.8)) * 0.7 * out_k;
		c = mix(main_c.rgb, hot_c.rgb, 0.5 + 0.5 * sin(wave * 3.0));
	} else if (style == 2) {
		float grow = 1.0 - pow(1.0 - min(1.0, k * 3.0), 3.0);
		float tooth = abs(fract(ang * 14.0 / 6.283) - 0.5) * 2.0;
		float edge = grow * (0.30 + 0.13 * tooth);
		float body = step(r, edge);
		float inner = step(r, edge * 0.72);
		float line = step(r, edge * 1.07) - body;
		float dots = step(length(fract(UV * vec2(aspect, 1.0) * 46.0) - 0.5), 0.30);
		c = mix(hot_c.rgb, main_c.rgb, inner);
		c = mix(c, c * 0.82, dots * (1.0 - inner));
		c = mix(c, vec3(0.05, 0.03, 0.1), line);
		a = max(body, line) * smoothstep(0.52, 0.30, k) * 0.9;
		float hole = smoothstep(0.06, 0.09, r + (1.0 - grow));
		a *= hole;
	} else if (style == 3) {
		float fan = step(0.5, fract(ang * 20.0 / 6.283));
		float reach = k * 1.3;
		float front = 1.0 - smoothstep(0.0, 0.05, abs(r - reach));
		a = (fan * 0.35 * smoothstep(reach, reach - 0.5, r) * step(r, reach) + front * 0.8) * out_k;
		c = mix(main_c.rgb, vec3(1.0, 0.95, 0.8), front);
	} else {
		float close = 0.5 * smoothstep(0.0, 0.35, k) * 0.36;
		float edge_y = min(UV.y, 1.0 - UV.y);
		float in_door = step(edge_y, close);
		float stripe = step(0.5, fract((UV.x * aspect + UV.y) * 9.0));
		float band = step(close - 0.03, edge_y) * in_door;
		c = mix(vec3(0.07, 0.07, 0.09), mix(vec3(0.05), main_c.rgb, stripe), band);
		a = in_door * 0.9 * out_k;
		float alarm = (0.5 + 0.5 * sin(k * 38.0)) * 0.22 * out_k;
		c = mix(hot_c.rgb, c, in_door);
		a = max(a, alarm * (1.0 - in_door));
	}
	COLOR = vec4(c, clamp(a, 0.0, 1.0));
}
