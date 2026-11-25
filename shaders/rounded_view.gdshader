shader_type canvas_item;
// Картинка 3D-превью в рамке: скруглённые углы и мягкое затемнение к краям.

uniform vec2 px_size = vec2(640.0, 440.0);
uniform float radius = 20.0;
uniform float vignette = 0.5;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 p = (UV - 0.5) * px_size;
	vec2 q = abs(p) - (px_size * 0.5 - vec2(radius));
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
	float a = clamp(0.5 - d, 0.0, 1.0);
	float v = smoothstep(0.95, 0.25, length((UV - 0.5) * vec2(1.25, 1.6)));
	COLOR = vec4(c.rgb * mix(1.0 - vignette, 1.0, v), a);
}
