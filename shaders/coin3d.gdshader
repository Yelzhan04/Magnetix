shader_type spatial;
render_mode blend_mix, cull_back, specular_schlick_ggx;
// Монета/жетон: вращение в вершинном шейдере (без затрат CPU), ободок и рельеф.

uniform vec4 albedo : source_color = vec4(1.0, 0.78, 0.2, 1.0);
uniform vec4 emission_color : source_color = vec4(1.0, 0.6, 0.1, 1.0);
uniform float emission_energy = 0.35;
uniform float spin_speed = 3.0;
uniform float metallic_v = 1.0;
uniform float roughness_v = 0.22;
uniform float face_on = 0.0;

varying float rr;
varying float cap;

void vertex() {
	rr = length(VERTEX.xz);
	cap = abs(NORMAL.y);
	// диск лежит в XZ → ставим «лицом» к камере (ось Z) и крутим вокруг мировой Y
	vec3 v = vec3(VERTEX.x, -VERTEX.z, VERTEX.y);
	vec3 n = vec3(NORMAL.x, -NORMAL.z, NORMAL.y);
	float a = TIME * spin_speed + MODEL_MATRIX[3].y * 1.7 + MODEL_MATRIX[3].x;
	a *= (1.0 - face_on);
	float c = cos(a);
	float s = sin(a);
	VERTEX = vec3(c * v.x + s * v.z, v.y, -s * v.x + c * v.z);
	NORMAL = vec3(c * n.x + s * n.z, n.y, -s * n.x + c * n.z);
}

void fragment() {
	// v10: ободок, поле и звезда — настоящая геометрия (Models3D.coin_mesh); здесь только
	// чуть светлее середина
	float inner = 1.0 - smoothstep(0.5, 0.56, rr / 0.18);
	vec3 col = albedo.rgb * (0.94 + 0.1 * inner * cap);
	float rim = smoothstep(0.76, 0.9, rr / 0.18);
	float glint = pow(max(0.0, dot(NORMAL, normalize(vec3(-0.55, 0.34, 0.76)))), 12.0);
	ALBEDO = mix(col, vec3(1.0, 0.74, 0.29), rim * 0.6);
	METALLIC = metallic_v;
	ROUGHNESS = roughness_v;
	EMISSION = emission_color.rgb * emission_energy * (0.74 + 0.38 * inner) + vec3(1.0, 0.86, 0.5) * glint * 0.7;
}
