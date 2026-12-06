extends RefCounted
## Himmel und Licht für den Strecken-Baukasten: Welt (Mond oder Stadt), Erde bzw. Mond am Himmel,
## Sonne und Tageszeit, Sterne, Dunst. Liefert Environment, Sonnenlicht und Boden.

const DEFAULT := {
	"world": "mond",      # "mond" oder "stadt"
	"p_size": 0.3,       # Größe von Erde/Mond (0…1)
	"p_az": 0.12,         # Richtung (0…1 = einmal rundherum)
	"p_el": 0.22,         # Höhe über dem Horizont (0…1)
	"p_bright": 0.7,      # Helligkeit (0…1)
	"haze": 0.15,         # Dunst/Weichheit (0…1)
	"tod": 0.5,           # Tageszeit: 0 Nacht · 0.5 Goldene Stunde · 1 Tag
	"sun_az": 0.62,       # Sonnenrichtung (0…1)
	"stars": 0.7,         # Sterne (0…1)
	"r_size": 0.333,      # Rennen: Streckengröße (0 → ×0,8 … 1 → ×2,0 der Baukasten-Meter; Standard ×1,2)
	"r_width": 0.375,     # Rennen: Fahrbahnbreite (0 → 70 % … 1 → 150 %; Standard 100 % wie Stadt und Mond)
	"dust": 0.4,          # schwebende Partikel in der Luft im Rennen (0…1) – fürs Geschwindigkeitsgefühl
}

const SKY_CODE := """
shader_type sky;
uniform vec3 top_col : source_color = vec3(0.0);
uniform vec3 hor_col : source_color = vec3(0.02);
uniform vec3 p_dir = vec3(0.0, 0.3, -1.0);
uniform float p_r = 0.12;
uniform float p_bright = 1.0;
uniform float haze = 0.2;
uniform int p_mode = 0;
uniform vec3 sun_dir = vec3(0.3, 0.4, 0.6);
uniform vec3 sun_col : source_color = vec3(1.0, 0.8, 0.6);
uniform float sun_glow = 0.3;
uniform float stars = 1.0;
uniform sampler2D etex : source_color, filter_linear_mipmap;
uniform sampler2D ctex : filter_linear_mipmap;
uniform sampler2D ntex : source_color, filter_linear_mipmap;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 col = mix(hor_col, top_col, smoothstep(-0.05, 0.55, d.y));
	// Sterne
	vec3 sp = d * 380.0;
	vec3 cell = floor(sp);
	float rnd = hash(cell);
	float st = step(1.0 - 0.02 * stars, rnd) * (1.0 - smoothstep(0.0, 0.45, length(fract(sp) - 0.5)));
	col += vec3(0.9, 0.93, 1.0) * st * (0.4 + 0.6 * hash(cell + 3.1)) * smoothstep(-0.02, 0.12, d.y) * stars;
	// Sonne (wird weiter unten von Erde/Mond verdeckt)
	float sd = max(dot(d, normalize(sun_dir)), 0.0);
	vec3 sun_add = sun_col * (pow(sd, 1200.0) * 10.0 + pow(sd, 10.0) * sun_glow);
	float cover = 0.0;
	// Erde bzw. Mond
	vec3 ed = normalize(p_dir);
	vec3 rt = normalize(cross(ed, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(rt, ed);
	if (dot(d, ed) > 0.0) {
		vec2 q = vec2(dot(d, rt), dot(d, up)) / p_r;
		float l = length(q);
		float edge = 0.008 + haze * 0.12;
		float disk = 1.0 - smoothstep(1.0 - edge, 1.0 + edge * 0.4, l);
		float z = sqrt(max(0.0, 1.0 - l * l));
		vec3 n = rt * q.x + up * q.y - ed * z;
		vec3 nn = vec3(q.x, q.y, z);
		float lon = atan(nn.x, nn.z) + 0.6;
		float lat = asin(clamp(nn.y, -1.0, 1.0));
		vec2 uv = vec2(lon / 6.2831853 + 0.5, 0.5 - lat / 3.1415927);
		float lit = clamp(dot(n, normalize(sun_dir)) * 1.6 + 0.15, 0.0, 1.0);
		vec3 pc;
		if (p_mode == 0) {
			vec3 day = texture(etex, uv).rgb;
			float cl = texture(ctex, uv).r;
			vec3 night = texture(ntex, uv).rgb;
			pc = mix(night * 0.9, mix(day, vec3(1.0), cl * 0.75), lit);
			pc += vec3(0.3, 0.55, 1.0) * pow(1.0 - z, 3.0) * (0.4 + lit);
		} else {
			pc = texture(etex, uv * vec2(2.0, 1.0)).rgb * (0.08 + 0.95 * lit) * vec3(1.0, 0.98, 0.95);
		}
		pc *= p_bright;
		pc = mix(pc, col + hor_col * 0.5, haze * 0.55);
		col = mix(col, pc, disk);
		cover = disk;
		if (p_mode == 0) {
			col += vec3(0.25, 0.45, 1.0) * (1.0 - smoothstep(1.0, 1.25 + haze, l)) * step(1.0, l) * 0.3 * p_bright;
		}
	}
	COLOR = col + sun_add * (1.0 - cover);
}
"""


static func merged(s: Dictionary) -> Dictionary:
	var r := DEFAULT.duplicate()
	for k in s:
		r[k] = s[k]
	return r


static func _dir(az: float, el: float) -> Vector3:
	var a := az * TAU
	var e := el
	return Vector3(sin(a) * cos(e), sin(e), -cos(a) * cos(e)).normalized()


# Tageszeit → [Sonnenhöhe (rad), Lichtfarbe, Energie, Himmel oben, Himmel Horizont, Umgebungslicht]
static func _tod(t: float, moon: bool) -> Array:
	var keys := [
		[0.0, deg_to_rad(28.0), Color(0.55, 0.65, 1.0), 0.45, Color(0.004, 0.006, 0.02), Color(0.03, 0.035, 0.08), Color(0.22, 0.26, 0.4)],
		[0.5, deg_to_rad(7.0), Color(1.0, 0.68, 0.4), 1.6, Color(0.05, 0.07, 0.18), Color(0.85, 0.45, 0.25), Color(0.45, 0.38, 0.36)],
		[1.0, deg_to_rad(55.0), Color(1.0, 0.97, 0.92), 1.35, Color(0.2, 0.4, 0.8), Color(0.65, 0.78, 0.92), Color(0.5, 0.55, 0.62)],
	]
	var a: Array = keys[0]
	var b: Array = keys[1]
	var f := 0.0
	if t <= 0.5:
		f = t / 0.5
	else:
		a = keys[1]
		b = keys[2]
		f = (t - 0.5) / 0.5
	var r := []
	for i in range(1, 7):
		var va = a[i]
		var vb = b[i]
		if va is Color:
			r.append((va as Color).lerp(vb, f))
		else:
			r.append(lerpf(va, vb, f))
	if moon:
		# kein Luftschleier: Himmel bleibt schwarz, nur das Licht ändert sich
		r[3] = Color(0, 0, 0)
		r[4] = Color(0.015, 0.015, 0.02).lerp(Color(0.05, 0.035, 0.03), clampf(1.0 - absf(t - 0.5) * 2.0, 0.0, 1.0))
	return r


static func build(s: Dictionary, env: Environment, sun: DirectionalLight3D, ground: MeshInstance3D) -> void:
	s = merged(s)
	var moon: bool = s.world == "mond"
	var td := _tod(float(s.tod), moon)
	var sun_dir := _dir(float(s.sun_az), float(td[0]))
	var mat: ShaderMaterial
	if env.sky and env.sky.sky_material is ShaderMaterial:
		mat = env.sky.sky_material
	else:
		var sh := Shader.new()
		sh.code = SKY_CODE
		mat = ShaderMaterial.new()
		mat.shader = sh
		var sky := Sky.new()
		sky.sky_material = mat
		sky.radiance_size = Sky.RADIANCE_SIZE_32
		env.sky = sky
	env.background_mode = Environment.BG_SKY
	mat.set_shader_parameter("top_col", td[3])
	mat.set_shader_parameter("hor_col", td[4])
	mat.set_shader_parameter("p_dir", _dir(float(s.p_az), lerpf(deg_to_rad(4.0), deg_to_rad(70.0), float(s.p_el))))
	mat.set_shader_parameter("p_r", lerpf(0.03, 0.42, float(s.p_size)))
	mat.set_shader_parameter("p_bright", lerpf(0.25, 1.6, float(s.p_bright)))
	mat.set_shader_parameter("haze", float(s.haze))
	mat.set_shader_parameter("sun_dir", sun_dir)
	mat.set_shader_parameter("sun_col", td[1])
	mat.set_shader_parameter("sun_glow", 0.6 if not moon else 0.15)
	var night := clampf(1.0 - float(s.tod) * 1.6, 0.0, 1.0)
	mat.set_shader_parameter("stars", float(s.stars) * (1.0 if moon else night))
	if moon:
		mat.set_shader_parameter("p_mode", 0)
		mat.set_shader_parameter("etex", load("res://tex/earth_day.jpg"))
		mat.set_shader_parameter("ctex", load("res://tex/earth_clouds.jpg"))
		mat.set_shader_parameter("ntex", load("res://tex/earth_night.jpg"))
	else:
		mat.set_shader_parameter("p_mode", 1)
		mat.set_shader_parameter("etex", load("res://tex/moon_ground.jpg"))
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = td[5]
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.fog_enabled = float(s.haze) > 0.02
	env.fog_light_color = (td[4] as Color).lerp(Color(0.3, 0.3, 0.35), 0.4) if not moon else Color(0.08, 0.07, 0.07)
	env.fog_density = 0.0035 * float(s.haze) * (0.4 if moon else 1.0)
	env.fog_sky_affect = 0.0
	sun.light_color = (td[1] as Color).lerp(Color(1, 0.97, 0.94), 0.45) if moon else td[1]   # Mondboden bleibt grau
	sun.light_energy = td[2]
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0
	sun.global_transform = Transform3D(Basis.looking_at(-sun_dir, Vector3.UP if absf(sun_dir.y) < 0.99 else Vector3.FORWARD), Vector3.ZERO)
	# Boden
	var gm := StandardMaterial3D.new()
	if moon:
		gm.albedo_texture = load("res://tex/moon_ground.jpg")
		gm.normal_enabled = true
		gm.normal_texture = load("res://tex/moon_ground_n.jpg")
		gm.albedo_color = Color(0.5, 0.56, 0.68)   # Textur ist bräunlich – Richtung Mondgrau ziehen
		gm.roughness = 0.95
	else:
		gm.albedo_color = Color(0.09, 0.1, 0.11)
		gm.roughness = 0.85
		if ResourceLoader.exists("res://tex/road2_cr.png"):
			gm.albedo_texture = load("res://tex/road2_cr.png")
			gm.albedo_color = Color(0.25, 0.26, 0.28)
	gm.uv1_triplanar = true
	gm.uv1_world_triplanar = true
	gm.uv1_scale = Vector3.ONE / 36.0
	ground.material_override = gm
