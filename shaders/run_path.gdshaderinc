// INFINITE RUN: трасса для видеокарты. Буфер RunPath лежит в текстуре 1024x4 (RGBA float):
// ряд 0 — место и полуширина, 1 — курс/тангаж/крен и просвет развилки,
// 2 — высота рукавов, число полос, дыры, 3 — миры A/B, доля смены, «бочка».
// Полотно и декор хранятся прямыми, а гнутся здесь: x — вбок, y — путь s, z — вверх.

const float RUN_STEP = 0.5;
const int RUN_N = 1024;
const float RUN_LANE = 1.9;

uniform sampler2D path_tex : filter_nearest, repeat_disable;
uniform float ball_s = 0.0;

struct RunFrame {
	vec3 origin;
	vec3 right;
	vec3 flat_right;
	vec3 fwd;
	vec3 up;
	float hw;
	float gap;
	vec2 lift;
};

vec4 run_cell(int i, int row) {
	return texelFetch(path_tex, ivec2(i % RUN_N, row), 0);
}

RunFrame run_frame(float s) {
	float k = max(0.0, s / RUN_STEP);
	int i = int(floor(k));
	float f = k - float(i);
	vec4 a0 = run_cell(i, 0);
	vec4 b0 = run_cell(i + 1, 0);
	vec4 a1 = run_cell(i, 1);
	vec4 b1 = run_cell(i + 1, 1);
	if (abs(b1.z - a1.z) > 3.0) {   // конец «бочки»: 2π и 0 — одно и то же
		b1.z = a1.z;
	}
	vec4 p = mix(a0, b0, f);
	vec4 e = mix(a1, b1, f);
	RunFrame r;
	r.origin = p.xyz;
	r.hw = p.w;
	r.gap = e.w;
	r.lift = mix(run_cell(i, 2).xy, run_cell(i + 1, 2).xy, f);
	float cy = cos(e.x);
	float sy = sin(e.x);
	float cp = cos(e.y);
	float sp = sin(e.y);
	r.fwd = vec3(sy * cp, cy * cp, sp);
	r.flat_right = vec3(cy, -sy, 0.0);
	vec3 up = cross(r.flat_right, r.fwd);
	float cr = cos(e.z);
	float sr = sin(e.z);
	r.right = r.flat_right * cr - up * sr;
	r.up = up * cr + r.flat_right * sr;
	return r;
}

// Дальние куски трассы поднимаются снизу. То же считает RunStage.rise() для предметов.
float run_rise(float s) {
	float k = clamp((s - ball_s - 72.0) / 32.0, 0.0, 1.0);
	return -k * k * 15.0;
}
