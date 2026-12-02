// AntiGrav Streckeneditor – Hindernis: dunkler Block mit Warnstreifen und leuchtender Kante
shader_type spatial;

uniform vec3 stripe_a : source_color = vec3(1.0, 0.55, 0.05);
uniform vec3 stripe_b : source_color = vec3(0.06, 0.06, 0.07);
uniform float stripes = 6.0;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float s = step(0.5, fract((lp.x + lp.y + lp.z) * stripes * 0.25));
	vec3 c = mix(stripe_b, stripe_a, s);
	ALBEDO = c;
	ROUGHNESS = 0.5;
	METALLIC = 0.2;
	EMISSION = stripe_a * s * 0.35;
}
