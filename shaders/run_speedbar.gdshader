shader_type canvas_item;
// Шкала скорости: 12 наклонных делений одним прямоугольником, от голубого к огненному.

uniform float k = 0.0;
uniform float boost = 0.0;
uniform float clock = 0.0;

void fragment() {
	float h = 0.45 + 0.55 * UV.x;
	float y = (UV.y - 1.0 + h) / h;
	float cell = (UV.x + (y - 1.0) * 0.018) * 12.0;
	float i = floor(cell);
	float f = fract(cell);
	float u = clamp(i / 11.0, 0.0, 1.0);
	vec3 c = mix(vec3(0.21, 0.84, 1.0), vec3(1.0, 0.83, 0.30), min(1.0, u * 1.8));
	c = mix(c, vec3(1.0, 0.35, 0.16), max(0.0, u * 2.0 - 1.0));
	c = mix(c, vec3(1.0), boost * (0.5 + 0.5 * sin(clock * 22.0 - i * 0.9)));
	float on = step(i + 0.5, k * 12.0);
	float a = step(0.0, y) * smoothstep(0.0, 0.10, f) * smoothstep(0.80, 0.70, f) * step(0.0, i) * step(i, 11.0);
	COLOR = vec4(mix(vec3(1.0), c, on), a * mix(0.16, 1.0, on));
}
