shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Аддитивная светящаяся плоскость: лучи, поля, зоны опасности.
// mode 0 — сплошная, 1 — полосы бегут по V, 2 — мягкий диск, 3 — кольцо, 4 — электрический шум, 5 — луч вдоль X,
// 6 — тонкий пунктирный круг (размах), 7 — полосатая квадратная рамка (место удара)

uniform vec4 color : source_color = vec4(1.0, 0.2, 0.3, 1.0);
uniform float strength = 1.0;
uniform int mode = 0;
uniform float freq = 6.0;
uniform float speed = 1.0;
uniform float edge = 0.0;
// Прозрачный SubViewport (превью скина): писать альфу по яркости, иначе вся плоскость становится непрозрачной.
uniform bool write_alpha = false;

float h(float x) { return fract(sin(x * 91.7) * 43758.5453); }

void fragment() {
	vec2 uv = UV;
	float a = 1.0;
	if (mode == 1) {
		a = 0.45 + 0.55 * smoothstep(0.3, 0.7, fract(uv.y * freq - TIME * speed));
		a *= 1.0 - pow(abs(uv.x - 0.5) * 2.0, 2.0);
	} else if (mode == 2) {
		float r = length(uv - 0.5) * 2.0;
		a = clamp(1.0 - r, 0.0, 1.0);
		a = a * a;
	} else if (mode == 3) {
		float r = length(uv - 0.5) * 2.0;
		a = smoothstep(0.75, 0.92, r) * smoothstep(1.0, 0.94, r);
		a += 0.15 * step(r, 1.0) * (0.5 + 0.5 * sin(r * freq * 6.28 - TIME * speed * 4.0));
	} else if (mode == 5) {
		// луч вдоль X: мягкий край поперёк, бегущие сгустки вдоль
		float across = 1.0 - abs(uv.y - 0.5) * 2.0;
		a = across * across * (0.65 + 0.35 * smoothstep(0.2, 0.8, fract(uv.x * freq - TIME * speed)));
	} else if (mode == 4) {
		float n = h(floor(uv.y * 40.0) + floor(TIME * 18.0));
		float x = abs(uv.x - 0.5 - (n - 0.5) * 0.5);
		a = smoothstep(0.12, 0.0, x) + 0.25 * smoothstep(0.5, 0.0, x);
	} else if (mode == 6) {
		vec2 q = uv - 0.5;
		float r = length(q) * 2.0;
		a = smoothstep(0.93, 0.95, r) * smoothstep(0.99, 0.97, r) * step(0.4, fract(atan(q.y, q.x) * 5.7296));
	} else if (mode == 7) {
		vec2 q = abs(uv - 0.5) * 2.0;
		float m = max(q.x, q.y);
		float stripe = step(0.5, fract((uv.x + uv.y) * 6.0));
		a = step(0.84, m) + 0.28 * stripe * step(m, 0.84);
	}
	if (edge > 0.0) {
		a *= smoothstep(0.0, edge, uv.x) * smoothstep(1.0, 1.0 - edge, uv.x);
	}
	ALBEDO = color.rgb * a * strength;
	if (write_alpha) {
		// Цвет после смешивания тот же (ALBEDO * ALPHA), а альфа растёт только там, где есть свечение
		float k = clamp(max(ALBEDO.r, max(ALBEDO.g, ALBEDO.b)), 0.001, 1.0);
		ALBEDO /= k;
		ALPHA = k;
	}
}
