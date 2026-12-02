// AntiGrav Streckeneditor – Boost-Streifen: leuchtende Pfeile, die in Fahrtrichtung laufen
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform vec3 color_a : source_color = vec3(0.2, 0.85, 1.0);
uniform vec3 color_b : source_color = vec3(1.0, 0.85, 0.25);
uniform float arrows = 5.0;
uniform float speed = 1.6;

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;           // 0 Mitte … 1 Rand
	float y = UV.y * arrows - TIME * speed;      // Pfeile laufen nach vorn
	float q = fract(y + x * 0.45);               // Spitze zeigt in Fahrtrichtung
	float chev = smoothstep(0.0, 0.08, q) * (1.0 - smoothstep(0.32, 0.42, q));
	float frame = smoothstep(0.86, 0.94, x);
	float fade = smoothstep(0.0, 0.08, UV.y) * (1.0 - smoothstep(0.92, 1.0, UV.y));
	vec3 col = mix(color_a, color_b, chev) * (0.25 + chev * 1.6) + color_a * frame * 1.2;
	ALBEDO = col * fade * 1.4;
}
