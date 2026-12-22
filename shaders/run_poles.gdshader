shader_type spatial;
render_mode unshaded, cull_back;
// Полюса магнитного шара: N и S светятся по-разному, включённый — ярче. UV.x: 0 — N, 1 — S, 0.5 — сталь.

uniform vec4 north : source_color = vec4(0.1, 0.8, 1.0, 1.0);
uniform vec4 south : source_color = vec4(1.0, 0.15, 0.3, 1.0);
uniform float side = 0.0;     // 0 — включён N, 1 — S
uniform float flash = 0.0;
uniform float clock = 0.0;

void fragment() {
	float light = 0.45 + 0.55 * clamp(dot(normalize(NORMAL), vec3(0.3, 0.7, 0.6)), 0.0, 1.0);
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	vec3 c;
	if (UV.x > 0.25 && UV.x < 0.75) {
		c = vec3(0.62, 0.7, 0.84) * light + rim * 0.5;
	} else {
		bool s = UV.x > 0.5;
		float on = s ? side : 1.0 - side;
		vec3 tint = s ? south.rgb : north.rgb;
		float beat = 0.85 + 0.15 * sin(clock * 11.0);
		c = tint * (0.5 * light + on * 0.75 * beat) + vec3(rim * 0.3 + on * 0.08 + flash * 0.6);
	}
	ALBEDO = c;
}
