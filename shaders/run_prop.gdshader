shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://shaders/calm.gdshaderinc"
// Препятствия, арки и предметы INFINITE RUN: одна поверхность на модель, цвет и яркость ламп — в
// вершинах (UV2.y), свет считается здесь же. Один материал на все миры — мало вызовов отрисовки.
// UV.x — насколько поверхность металлическая: в ней отражаются горизонт и огни дороги.

uniform float clock = 0.0;
uniform vec4 haze : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 sheen : source_color = vec4(0.5, 0.7, 1.0, 1.0);   // цвет света мира
uniform float run = 0.0;       // путь шара: блики на металле бегут вместе с дорогой
uniform float energy = 0.0;
varying vec3 wn;
varying vec3 wp;
varying float metal;
varying flat int scenery;       // UV.y: 0 — предмет на дороге, иначе номер мира + 1: дальний план

void vertex() {
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = n;
	metal = UV.x;
	scenery = int(UV.y + 0.5);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - wp);
	float diffuse = 0.55 * max(0.0, dot(n, to_cam)) + 0.55 * max(0.0, dot(n, MODEL_MATRIX[2].xyz / length(MODEL_MATRIX[2].xyz)));
	float lamp = UV2.y;
	if (UV2.x == 3.0) {
		lamp *= 0.65 + 0.35 * sin(clock * 9.0);
	}
	lamp *= 1.0 + energy * 0.18;
	COLOR.rgb *= 0.34 + 0.6 * diffuse + lamp;
}

void fragment() {
	vec3 eye = normalize(CAMERA_POSITION_WORLD - wp);
	float facing = abs(dot(wn, eye));
	float rim = pow(1.0 - facing, 3.0);
	vec3 r = reflect(-eye, wn);
	// в металле видно светлый горизонт и полосы огней по сторонам дороги
	float sky = smoothstep(-0.25, 0.1, r.z) * (1.0 - smoothstep(0.1, 0.65, r.z));
	float bars = smoothstep(0.72, 0.95, sin(r.x * 9.0 + r.y * 4.0 + run * 0.22) * 0.5 + 0.5);
	vec3 col = COLOR.rgb + sheen.rgb * (rim * 0.35 + metal * (sky * 0.22 + bars * 0.26));
	if (scenery > 0) {
		col = calm(col, scenery - 1, scenery == 3 ? 0.8 : 1.0);
	}
	float d = smoothstep(40.0, 104.0, -VERTEX.z) * haze.a;
	ALBEDO = mix(col, haze.rgb, d);
}
