shader_type spatial;
render_mode blend_mix, cull_back, specular_schlick_ggx;
// Энергетическое ядро шара: процедурная «текстура» скина + светящийся центр + ободок цвета полюса.
// pattern: 0 стандарт, 1 плазма, 2 огонь, 3 лёд, 4 токсик, 5 галактика, 6 электро, (12 радуга, 13 пульсар — v8)
//          7 золото, 8 чёрная дыра, 9 квант, 10 кибер, 11 алмаз

uniform vec4 core_color : source_color = vec4(0.7, 0.97, 1.0, 1.0);
uniform vec4 glow_color : source_color = vec4(0.0, 0.85, 1.0, 1.0);
uniform vec4 pole_color : source_color = vec4(0.0, 0.9, 1.0, 1.0);
uniform int pattern = 0;
uniform float intensity = 1.0;
uniform float alpha_mul = 1.0;
uniform float flash = 0.0;
uniform float hurt = 0.0;
uniform float metal = 0.25;
uniform bool north = true;
uniform float surge = 0.;
uniform float spin = 1.0;

varying vec3 lp;

void vertex() {
	lp = normalize(VERTEX);
}

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x),
				   mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
				   mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 3; i++) {
		s += a * vnoise(p);
		p *= 2.07;
		a *= 0.5;
	}
	return s;
}

float cells(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float d = 1.0;
	for (int x = -1; x <= 1; x++)
	for (int y = -1; y <= 1; y++)
	for (int z = -1; z <= 1; z++) {
		vec3 g = vec3(float(x), float(y), float(z));
		vec3 o = vec3(hash3(i + g), hash3(i + g + 7.1), hash3(i + g + 3.3));
		d = min(d, length(g + o - f));
	}
	return d;
}

mat3 rot_z(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(c, s, 0.0), vec3(-s, c, 0.0), vec3(0.0, 0.0, 1.0));
}

void fragment() {
	float t = TIME * spin;
	vec3 p = rot_z(t * 0.7) * lp;
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - facing, 2.2);
	float center = pow(facing, 3.0);
	float pat = 0.0;
	float rough = 0.25;
	float met = metal;
	vec3 base;
	if (pattern == 1) {            // плазма
		vec3 q = p * 2.2 + vec3(0.0, 0.0, t * 0.6);
		pat = fbm(q + fbm(q + t * 0.4) * 2.0);
		pat = smoothstep(0.35, 0.75, pat);
	} else if (pattern == 2) {     // огонь
		pat = fbm(vec3(p.x * 3.0, p.y * 3.0 - t * 2.5, p.z * 3.0));
		pat = smoothstep(0.3, 0.8, pat + p.y * 0.25);
	} else if (pattern == 3) {     // лёд
		float c = cells(p * 3.5);
		pat = 1.0 - smoothstep(0.0, 0.35, abs(c - 0.55));
		pat = max(pat, 0.35 * (1.0 - c));
		rough = 0.05;
	} else if (pattern == 4) {     // токсик
		float c = cells(p * 4.0 + vec3(0.0, t * 0.8, 0.0));
		pat = smoothstep(0.42, 0.18, c);
	} else if (pattern == 5) {     // галактика
		float ang = atan(p.y, p.x);
		float r = length(p.xy);
		pat = 0.5 + 0.5 * sin(ang * 2.0 + r * 9.0 - t * 2.0);
		pat = pow(pat, 3.0) * (1.0 - r * 0.6);
		pat += step(0.985, hash3(floor(lp * 40.0))) * 1.5;
	} else if (pattern == 6) {     // электро
		float n = fbm(p * 3.0 + vec3(t * 1.7, -t, t * 0.5));
		pat = 1.0 - smoothstep(0.0, 0.06, abs(n - 0.5));
	} else if (pattern == 7) {     // золото
		pat = 0.5 + 0.5 * sin(p.y * 14.0 + t * 3.0);
		pat = pow(pat, 6.0);
		met = 1.0;
		rough = 0.15;
	} else if (pattern == 8) {     // чёрная дыра
		pat = 0.0;
		fres = pow(1.0 - facing, 1.4);
	} else if (pattern == 9) {     // квант
		pat = step(0.5, fract(p.y * 6.0 + t * 1.5)) * step(0.4, vnoise(vec3(floor(t * 12.0), p.y * 4.0, 0.0)));
		pat = mix(pat, 0.5 + 0.5 * sin(t * 20.0), 0.2);
	} else if (pattern == 10) {    // кибер
		vec2 g = abs(fract(vec2(atan(p.y, p.x) * 1.9, p.z * 4.0)) - 0.5);
		pat = 1.0 - smoothstep(0.0, 0.06, min(g.x, g.y));
		pat = max(pat, smoothstep(0.05, 0.0, abs(fract(p.z * 0.5 - t * 0.6) - 0.5)));
	} else if (pattern == 11) {    // алмаз
		float c = cells(lp * 4.0);
		pat = smoothstep(0.25, 0.0, c) + step(0.97, hash3(floor(lp * 30.0 + floor(t * 3.0)))) * 2.0;
		met = 0.6;
		rough = 0.02;
	} else if (pattern == 12) {    // радуга (v8, анимированный): цветные полосы бегут по шару
		pat = 0.5 + 0.5 * sin(p.y * 7.0 - t * 3.0);
	} else if (pattern == 13) {    // пульсар (v8, анимированный): удары «сердца» — кольца от центра
		float beat = pow(max(0.0, sin(TIME * 3.2)), 12.0) + 0.6 * pow(max(0.0, sin(TIME * 3.2 - 0.6)), 12.0);
		float r = length(p.xy);
		pat = pow(0.5 + 0.5 * sin(r * 16.0 - TIME * 9.0), 5.0) * (0.35 + beat) + beat * 0.6;
	} else {                       // стандарт: энергетические прожилки
		float stripe = abs(dot(lp, vec3(-0.42, 0.88, 0.21)));
		pat = 1.0 - smoothstep(0.012, 0.045, abs(stripe - 0.19));
		rough = 0.17;
	}
	base = mix(core_color.rgb, glow_color.rgb, clamp(pat, 0.0, 1.0));
	if (pattern == 12) {
		float h = fract(p.y * 0.35 + TIME * 0.18);
		vec3 rainbow = clamp(abs(fract(h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
		base = mix(core_color.rgb, rainbow, 0.35 + 0.65 * pat);
	}
	vec3 hurt_col = vec3(1.0, 0.15, 0.1);
	ALBEDO = mix(base * 0.35, hurt_col, hurt * 0.6);
	METALLIC = met;
	ROUGHNESS = rough;
	vec3 em = base * (0.25 + 0.9 * pat) + core_color.rgb * center * 0.5;
	em += pole_color.rgb * (fres * 2.0 + 0.35);
	if (pattern == 8) {
		em = pole_color.rgb * fres * 3.5 + glow_color.rgb * pow(fres, 3.0) * 4.0;
	}
	if (pattern == 0) {
		vec3 enamel = mix(pole_color.rgb, glow_color.rgb, 0.2);
		float spec = pow(max(0.0, dot(NORMAL, normalize(vec3(-0.44,0.52,0.73)))), 32.0);
		ALBEDO = mix(enamel * (0.6 + 0.4 * facing), hurt_col, hurt);
		em = enamel * (0.28 + 0.25 * center + fres * 1.5) + vec3(spec + pat * 0.44);
	}
	// Camera-facing enamel badge. Signed distance strokes stay crisp in the shop.
	vec2 badge=NORMAL.xy;
	float aperture=length(badge);
	float disc=1.-smoothstep(0.54,0.60,aperture);
	float bezel=1.-smoothstep(0.018,0.058,abs(aperture-0.60));
	vec2 q=badge*vec2(1.,0.85);
	float stem=abs(abs(q.x)-0.195);
	float diag=abs(q.y+q.x*1.32)*0.60;
	float letter=min(stem,diag);
	if(!north){
		float bars=min(abs(q.y),abs(abs(q.y)-0.255));
		letter=min(bars,abs(q.x+0.192*sign(q.y)));
	}
	float mask=(1.-smoothstep(0.035,0.083,letter))*(1.-smoothstep(0.0,0.046,max(abs(q.x)-0.224,abs(q.y)-0.28)));
	ALBEDO=mix(ALBEDO,vec3(0.012,0.02,0.05),disc);
	em=mix(em,vec3(0.018,0.027,0.06)+vec3(mask),disc);
	em+=pole_color.rgb*(bezel*0.74+surge*(1.-smoothstep(0.,0.14,abs(aperture-(1.-surge)))));
	em += vec3(flash * 0.65) + hurt_col * hurt * 1.35;
	EMISSION = em * intensity;
	ALPHA = alpha_mul;
}
