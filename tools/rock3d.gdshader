shader_type spatial;
// Stone and ore material for baked rock sprites: two-tone noise body
// with optional glowing or metallic veins.
render_mode cull_back;

uniform vec3 col_a : source_color = vec3(0.55, 0.5, 0.46);
uniform vec3 col_b : source_color = vec3(0.32, 0.29, 0.27);
uniform vec3 vein_col : source_color = vec3(1.0, 0.6, 0.2);
uniform float vein_amt = 0.0;
uniform float vein_emit = 0.0;
uniform float metal = 0.0;
uniform float vein_metal = 0.0;
uniform float rough = 0.85;
uniform float nscale = 2.5;
uniform vec3 emit_col : source_color = vec3(0.0);
uniform float emit = 0.0;
uniform float seed = 0.0;

varying vec3 lp;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.17, 0.23) + seed);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 5; i++) {
		s += a * vnoise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return s;
}

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float n = fbm(lp * nscale);
	vec3 c = mix(col_b, col_a, smoothstep(0.32, 0.68, n));
	float r = 1.0 - abs(fbm(lp * nscale * 0.8 + 7.3) * 2.0 - 1.0);
	float th = 1.0 - vein_amt * 0.11;
	float vm = vein_amt > 0.0 ? smoothstep(th, th + 0.02, r) : 0.0;
	ALBEDO = mix(c, vein_col, vm);
	METALLIC = mix(metal, vein_metal, vm);
	ROUGHNESS = mix(rough, 0.28, vm);
	EMISSION = vein_col * vm * vein_emit + emit_col * emit;
}
