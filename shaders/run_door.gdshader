shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Окно в портале следующего мира: за ним видно его небо. Чем ближе шар, тем шире окно открыто;
// у самого портала его уже нет, и дорога за ним видна целиком. Каждый мир открывается по-своему.

uniform sampler2D sky : source_color, repeat_disable;
uniform vec4 sky_rect = vec4(0.0, 0.0, 1.0, 1.0);   // место неба на экране: начало и размер
uniform float open = 0.0;                           // 0 закрыто, 1 открыто полностью
uniform float clock = 0.0;
uniform int style = 0;                              // мир: 0 неон, 1 квант, 2 комикс, 3 золото, 4 завод
uniform vec4 edge_c : source_color = vec4(1.0);
varying vec2 p;                                     // −1..1 от середины портала

float hash(vec2 q) {
	return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	p = VERTEX.xy;
}

void fragment() {
	float r = length(p);
	vec2 bend = vec2(0.0);
	float left = 1.0;      // что ещё закрыто
	float line = 0.0;
	if (style == 0) {      // неоновая сетка гаснет клетками
		vec2 g = p * 7.0;
		vec2 f = abs(fract(g) - 0.5);
		left = step(open * 1.15, hash(floor(g)) * 0.7 + (1.0 - r) * 0.3 + 0.1);
		line = smoothstep(0.44, 0.5, max(f.x, f.y)) * (0.5 + 0.5 * step(0.7, fract(p.y * 0.7 - clock * 0.8)));
	} else if (style == 1) {   // пространство сжимается к краю
		float hole = open * 1.1;
		left = smoothstep(hole - 0.04, hole + 0.02, r);
		float wave = sin(r * 22.0 - clock * 5.0);
		bend = normalize(p + vec2(0.0001)) * (wave * 0.012 + open * 0.10);
		line = smoothstep(0.86, 1.0, wave) * 0.6 + 1.0 - smoothstep(0.0, 0.07, abs(r - hole));
	} else if (style == 2) {   // комикс: точки растра тают
		vec2 g = p * 8.0;
		g.x += 0.5 * mod(floor(g.y), 2.0);
		float d = length(fract(g) - 0.5);
		float size = mix(0.78, 0.0, clamp(open * 1.4 - (1.0 - r) * 0.4, 0.0, 1.0));
		left = step(d, size);
		line = left * step(size - 0.09, d) * step(0.02, open);
	} else if (style == 3) {   // золотые створки разъезжаются
		float slit = open * 1.05;
		float x = abs(p.x) - slit;
		left = step(0.0, x);
		float fan = abs(fract(atan(p.y + 1.0, x + 0.001) * 3.2) - 0.5);
		line = left * max(1.0 - smoothstep(0.0, 0.05, x), 0.5 * (1.0 - smoothstep(0.03, 0.07, fan)));
	} else {                   // шлюз поднимается секциями
		float lift = floor(open * 8.0 + 0.0001) / 8.0 * 2.0 - 1.0 + smoothstep(0.6, 1.0, fract(open * 8.0)) * 0.25;
		float y = p.y - lift;
		left = step(0.0, y);
		line = left * max(1.0 - smoothstep(0.0, 0.05, y), 0.45 * step(0.9, fract(y * 4.0)));
	}
	vec2 uv = (SCREEN_UV - sky_rect.xy) / sky_rect.zw + bend;
	vec3 col = texture(sky, clamp(uv, vec2(0.0), vec2(1.0))).rgb;
	ALBEDO = mix(col * 1.25, edge_c.rgb, clamp(line, 0.0, 1.0) * 0.75);
	ALPHA = clamp(left * 0.86 + line * 0.5, 0.0, 0.92) * (1.0 - smoothstep(0.92, 1.0, open));
}
