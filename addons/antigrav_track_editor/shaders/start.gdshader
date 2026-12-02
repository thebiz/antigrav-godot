// AntiGrav Streckeneditor – Start-/Ziellinie: Schachbrett quer über die Fahrbahn
shader_type spatial;
render_mode cull_disabled;

uniform float squares_across = 16.0;

void fragment() {
	vec2 g = floor(vec2(UV.x * squares_across, UV.y * 2.0));
	float ch = mod(g.x + g.y, 2.0);
	ALBEDO = mix(vec3(0.03), vec3(0.95), ch);
	ROUGHNESS = 0.6;
}
