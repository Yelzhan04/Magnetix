shader_type canvas_item;
// Края экрана INFINITE RUN: цвет предупреждений и бонусов плюс линии скорости. Середина экрана
// чистая: дорогу и препятствия эффект не закрывает.

uniform vec4 color : source_color = vec4(1.0, 0.2, 0.2, 1.0);
uniform float strength = 0.0;
uniform float speed = 0.0;      // 0..1
uniform float clock = 0.0;
uniform vec4 streak_c : source_color = vec4(0.8, 0.93, 1.0, 1.0);

float h1(float x) {
	return fract(sin(x * 91.7) * 43758.5453);
}

void fragment() {
	vec2 q = UV - vec2(0.5, 0.42);
	vec2 p = abs(UV - 0.5) * 2.0;
	float e = max(pow(p.x, 4.0), pow(p.y, 7.0) * 0.8);
	float a = clamp(e * strength, 0.0, 0.85);
	vec3 c = color.rgb;
	if (speed > 0.01) {
		float ang = atan(q.y, q.x) * 14.0;
		float id = floor(ang);
		float r = length(q * vec2(1.25, 1.0));
		float across = 1.0 - abs(fract(ang) - 0.5) * 2.0;
		float run = fract(r * (0.9 + h1(id)) - clock * (1.6 + 1.5 * h1(id + 7.0)) + h1(id + 3.0));
		float line = smoothstep(0.62, 0.95, run) * smoothstep(0.0, 0.5, across) * step(0.42, h1(id + floor(clock * 2.0) * 0.13));
		float rim = smoothstep(0.42, 0.72, r);
		float s = line * rim * speed * 0.42;
		c = mix(c, streak_c.rgb, s / max(0.001, s + a));
		a = max(a, s);
	}
	COLOR = vec4(c, a);
}
