shader_type spatial;
// Glossy, self-lit crystal material for baked sprites.
render_mode cull_back;

uniform vec3 col : source_color = vec3(0.7, 0.5, 1.0);
uniform vec3 col2 : source_color = vec3(0.3, 0.15, 0.6);
uniform float emit = 0.5;
uniform float rough = 0.12;
uniform float metal = 0.25;
uniform float grad = 0.8;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 c = mix(col2, col, clamp(lp.y * grad + 0.45, 0.0, 1.0));
	ALBEDO = c;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.9;
	EMISSION = c * emit * 0.5 + col * fres * 0.55;
}
