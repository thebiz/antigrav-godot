// AntiGrav Streckeneditor – Fahrbahn: Textur (optional) + Randlinien + gestrichelte Mittellinie
// UV.x läuft quer über die Fahrbahn (0 = linker Rand, 1 = rechter Rand), UV.y entlang der Strecke (1 = eine Texturlänge)
shader_type spatial;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ntex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_tex = false;
uniform bool has_ntex = false;
uniform vec3 base_color : source_color = vec3(0.13, 0.135, 0.15);
uniform vec3 line_color : source_color = vec3(0.92, 0.92, 0.95);
uniform float dashes_per_tile = 2.0;

void fragment() {
	vec3 c = base_color;
	float rough = 0.75;
	if (has_tex) {
		vec4 t = texture(tex, UV);
		c = t.rgb;
		rough = mix(0.55, 0.95, t.a);
	}
	if (has_ntex) {
		NORMAL_MAP = texture(ntex, UV).rgb;
	}
	float u = UV.x;
	float aa = fwidth(u) * 1.5;
	// Randlinien
	float edge = smoothstep(0.012 - aa, 0.012, u) * (1.0 - smoothstep(0.026, 0.026 + aa, u));
	edge += smoothstep(0.974 - aa, 0.974, u) * (1.0 - smoothstep(0.988, 0.988 + aa, u));
	// Mittellinie, gestrichelt
	float mid = 1.0 - smoothstep(0.006, 0.006 + aa, abs(u - 0.5));
	mid *= step(0.45, fract(UV.y * dashes_per_tile));
	float l = clamp(edge + mid, 0.0, 1.0);
	ALBEDO = mix(c, line_color, l * 0.85);
	ROUGHNESS = mix(rough, 0.5, l);
	METALLIC = 0.0;
}
