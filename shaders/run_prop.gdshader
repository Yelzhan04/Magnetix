shader_type spatial;
render_mode unshaded, cull_disabled;
// Препятствия, арки и предметы INFINITE RUN: одна поверхность на модель, цвет и яркость ламп — в
// вершинах (UV2.y), свет считается здесь же. Один материал на все миры — мало вызовов отрисовки.

uniform float clock = 0.0;
uniform vec4 haze : source_color = vec4(0.0, 0.0, 0.0, 0.0);
varying vec3 mpos;

void vertex() {
	mpos = VERTEX;
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float diffuse = 0.55 * max(0.0, dot(n, to_cam)) + 0.55 * max(0.0, dot(n, MODEL_MATRIX[2].xyz / length(MODEL_MATRIX[2].xyz)));
	float lamp = UV2.y;
	if (UV2.x == 3.0) {
		lamp *= 0.65 + 0.35 * sin(clock * 9.0);
	}
	COLOR.rgb *= 0.34 + 0.6 * diffuse + lamp;
}

void fragment() {
	float d = smoothstep(40.0, 104.0, -VERTEX.z) * haze.a;
	ALBEDO = mix(COLOR.rgb, haze.rgb, d);
}
