extends RefCounted
## Deko für den Strecken-Baukasten: Katalog je Welt, Modelle bauen, automatisch richtig hinstellen.
## Regeln: "road" = auf der Fahrbahn (sonst Boden) · "arch" = über die Fahrbahn · "side" = neben die Fahrbahn,
## zur Strecke gedreht · "ground" = auf den Boden, zur Strecke gedreht · "air" = schwebt (Luftschiff)

const GROUND_Y := -0.6

const CAT := {
	"boostpad": {"name": "Boost", "rule": "onroad", "h": 0.2, "r": 3.0},
	"waffe": {"name": "Waffen", "rule": "onroad", "h": 7.0, "r": 1.6},
	"rakete": {"name": "Rakete", "rule": "ground", "glb": "res://moon/saturn5.glb", "h": 70.0, "r": 7.0},
	"schuessel": {"name": "Schüssel", "rule": "ground", "glb": "res://moon/dish70.glb", "h": 24.0, "r": 12.0},
	"habitat": {"name": "Habitat", "rule": "ground", "glb": "res://moon/habitat.glb", "h": 7.0, "r": 9.0},
	"antenne": {"name": "Antenne", "rule": "ground", "h": 26.0, "r": 3.0},
	"felsen": {"name": "Felsen", "rule": "ground", "h": 5.0, "r": 5.0},
	"tribuene": {"name": "Tribüne", "rule": "side", "h": 9.0, "r": 16.0},
	"zielbogen": {"name": "Zielbogen", "rule": "arch", "h": 10.0, "r": 4.0},
	"lampe": {"name": "Lampe", "rule": "side", "h": 10.0, "r": 1.0},
	"werbetafel": {"name": "Werbetafel", "rule": "side", "h": 9.0, "r": 6.0},
	"tonne": {"name": "Tonne", "rule": "road", "glb": "res://city/barrel.glb", "h": 1.5, "r": 0.8, "solid": true},
	"kegel": {"name": "Kegel", "rule": "road", "glb": "res://city/cone.glb", "h": 1.0, "r": 0.5, "solid": true},
	"baum": {"name": "Baum", "rule": "ground", "h": 12.0, "r": 4.0},
	"hochhaus": {"name": "Hochhaus", "rule": "ground", "h": 60.0, "r": 12.0},
	"luftschiff": {"name": "Luftschiff", "rule": "air", "glb": "res://city/blimp.glb", "h": 12.0, "r": 20.0},
}
const WORLD := {
	"mond": ["boostpad", "waffe", "rakete", "schuessel", "habitat", "antenne", "felsen", "tribuene", "zielbogen", "lampe", "tonne", "kegel"],
	"stadt": ["boostpad", "waffe", "baum", "hochhaus", "tribuene", "zielbogen", "lampe", "werbetafel", "tonne", "kegel", "luftschiff", "felsen"],
}

static var _mats := {}


static func _mat(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	match key:
		"metal":
			m.albedo_color = Color(0.55, 0.57, 0.6)
			m.metallic = 0.7
			m.roughness = 0.35
		"dark":
			m.albedo_color = Color(0.12, 0.13, 0.15)
			m.metallic = 0.4
			m.roughness = 0.5
		"seat":
			m.albedo_color = Color(0.22, 0.24, 0.3)
			m.roughness = 0.7
		"neon_c":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(0.35, 0.95, 1.0) * 1.6
		"neon_m":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.35, 0.85) * 1.6
		"lamp":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.85, 0.6) * 2.0
		"red":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.15, 0.1) * 2.0
		"rock":
			if ResourceLoader.exists("res://tex/moon_rock.jpg"):
				m.albedo_texture = load("res://tex/moon_rock.jpg")
			m.albedo_color = Color(0.6, 0.58, 0.55)
			m.roughness = 0.95
			m.uv1_triplanar = true
		"bark":
			m.albedo_color = Color(0.25, 0.17, 0.1)
			m.roughness = 0.9
		"leaf":
			m.albedo_color = Color(0.16, 0.36, 0.14)
			m.roughness = 0.85
		"crowd":
			m.albedo_color = Color(0.9, 0.5, 0.25)
			m.roughness = 0.8
		"board":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(0.08, 0.06, 0.12)
		"window":
			var sm := ShaderMaterial.new()
			var sh := Shader.new()
			sh.code = """
shader_type spatial;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	vec2 g = vec2(lp.x + lp.z, lp.y);
	vec2 c = floor(g / vec2(2.4, 3.2));
	vec2 f = fract(g / vec2(2.4, 3.2));
	float win = step(0.2, f.x) * step(f.x, 0.8) * step(0.25, f.y) * step(f.y, 0.75);
	float on = step(0.55, fract(sin(dot(c, vec2(12.9898, 78.233))) * 43758.5453));
	ALBEDO = vec3(0.08, 0.09, 0.11);
	ROUGHNESS = 0.4;
	METALLIC = 0.5;
	EMISSION = vec3(1.0, 0.8, 0.5) * win * on * 1.4;
}
"""
			sm.shader = sh
			_mats[key] = sm
			return sm
	_mats[key] = m
	return m


static func _mi(mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	return mi


static func _box(sz: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = sz
	return b


static func _cyl(r0: float, r1: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r0
	c.bottom_radius = r1
	c.height = h
	c.radial_segments = 16
	return c


static func _aabb(root: Node3D) -> AABB:
	var bb := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != root:
			if n is Node3D:
				xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var a: AABB = xf * (mi as MeshInstance3D).get_aabb()
		bb = a if first else bb.merge(a)
		first = false
	return bb


## Modell bauen: Unterkante bei y = 0, Mitte bei x = z = 0, Vorderseite zeigt nach −Z.
## w = Fahrbahnbreite (für den Zielbogen)
static func make(id: String, w: float = 16.0) -> Node3D:
	var c: Dictionary = CAT[id]
	var root := Node3D.new()
	root.name = id
	if c.has("glb") and ResourceLoader.exists(c.glb):
		var n: Node3D = load(c.glb).instantiate()
		var holder := Node3D.new()
		holder.add_child(n)
		var bb := _aabb(holder)
		var s := float(c.h) / maxf(0.01, bb.size.y)
		if id == "luftschiff":
			s = 40.0 / maxf(0.01, maxf(bb.size.x, bb.size.z))
		n.scale = Vector3.ONE * s
		n.position = -Vector3(bb.get_center().x, bb.position.y, bb.get_center().z) * s
		root.add_child(holder)
	else:
		match id:
			"boostpad":
				pass   # das Leuchtfeld baut die Strecke selbst (wie im Spiel, mit Schub beim Drüberfahren)
			"waffe":
				root.add_child(_pillar())
			"antenne":
				root.add_child(_mi(_cyl(0.25, 0.7, 26.0), _mat("metal"), Vector3(0, 13, 0)))
				for k in 3:
					var a := k * TAU / 3.0
					root.add_child(_mi(_cyl(1.4, 0.2, 0.6), _mat("metal"), Vector3(cos(a) * 0.9, 16.0 + k * 3.0, sin(a) * 0.9), Vector3(0, 0, PI * 0.5)))
				var sp := SphereMesh.new()
				sp.radius = 0.5
				sp.height = 1.0
				root.add_child(_mi(sp, _mat("red"), Vector3(0, 26.3, 0)))
			"felsen":
				var sp := SphereMesh.new()
				sp.radius = 3.0
				sp.height = 4.6
				sp.radial_segments = 9
				sp.rings = 6
				root.add_child(_mi(sp, _mat("rock"), Vector3(0, 1.4, 0), Vector3(0.2, 0.7, 0.1), Vector3(1.4, 1.0, 1.1)))
				root.add_child(_mi(sp, _mat("rock"), Vector3(2.6, 0.8, 1.2), Vector3(0.5, 1.7, 0.3), Vector3(0.6, 0.55, 0.7)))
			"tribuene":
				# Stufen steigen nach hinten (+Z) an, Vorderkante bei z = 0
				for k in 6:
					root.add_child(_mi(_box(Vector3(30, 1.2 * (k + 1), 2.0)), _mat("seat"), Vector3(0, 0.6 * (k + 1), 1.0 + 2.0 * k)))
					var crowd := _mi(_box(Vector3(28, 0.8, 0.6)), _mat("crowd"), Vector3(0, 1.2 * (k + 1) + 0.4, 1.4 + 2.0 * k))
					root.add_child(crowd)
				root.add_child(_mi(_box(Vector3(32, 0.4, 14)), _mat("dark"), Vector3(0, 9.6, 6.0), Vector3(-0.12, 0, 0)))
				for x in [-15.5, 15.5]:
					root.add_child(_mi(_box(Vector3(0.5, 9.6, 0.5)), _mat("metal"), Vector3(x, 4.8, 12.5)))
				root.add_child(_mi(_box(Vector3(30, 0.15, 0.15)), _mat("neon_c"), Vector3(0, 9.3, -0.8)))
			"zielbogen":
				var half := w * 0.5 + 1.5
				for sd in [-1.0, 1.0]:
					root.add_child(_mi(_box(Vector3(1.2, 10.0, 1.2)), _mat("metal"), Vector3(sd * half, 5.0, 0)))
					root.add_child(_mi(_box(Vector3(0.15, 9.0, 0.15)), _mat("neon_c" if sd < 0 else "neon_m"), Vector3(sd * (half - 0.7), 5.0, -0.65)))
				root.add_child(_mi(_box(Vector3(half * 2.0 + 1.2, 2.2, 1.0)), _mat("dark"), Vector3(0, 10.6, 0)))
				root.add_child(_mi(_box(Vector3(half * 2.0, 0.18, 0.15)), _mat("neon_c"), Vector3(0, 9.5, -0.55)))
				var lb := Label3D.new()
				lb.text = "START · ZIEL"
				lb.font_size = 96
				lb.pixel_size = 0.012
				lb.position = Vector3(0, 10.6, 0.52)   # Anfahrtsseite (+Z)
				lb.modulate = Color(1, 0.8, 0.55)
				lb.outline_size = 0
				lb.double_sided = false
				root.add_child(lb)
				var lb2 := lb.duplicate() as Label3D
				lb2.rotation.y = PI
				lb2.position.z = -0.52
				root.add_child(lb2)
			"lampe":
				root.add_child(_mi(_cyl(0.15, 0.25, 10.0), _mat("metal"), Vector3(0, 5, 0)))
				root.add_child(_mi(_box(Vector3(0.25, 0.25, 3.0)), _mat("metal"), Vector3(0, 9.9, -1.4)))
				root.add_child(_mi(_box(Vector3(0.7, 0.2, 1.4)), _mat("lamp"), Vector3(0, 9.7, -2.6)))
			"werbetafel":
				for x in [-3.5, 3.5]:
					root.add_child(_mi(_box(Vector3(0.4, 5.0, 0.4)), _mat("metal"), Vector3(x, 2.5, 0.3)))
				root.add_child(_mi(_box(Vector3(11, 4.6, 0.4)), _mat("board"), Vector3(0, 6.6, 0)))
				root.add_child(_mi(_box(Vector3(11.2, 0.15, 0.15)), _mat("neon_m"), Vector3(0, 8.95, -0.25)))
				root.add_child(_mi(_box(Vector3(11.2, 0.15, 0.15)), _mat("neon_m"), Vector3(0, 4.25, -0.25)))
				var lb := Label3D.new()
				lb.text = "ΛNTIGRΛV"
				lb.font_size = 110
				lb.pixel_size = 0.016
				lb.position = Vector3(0, 6.6, -0.22)
				lb.rotation.y = PI
				lb.double_sided = false
				lb.modulate = Color(0.5, 0.95, 1.0)
				root.add_child(lb)
			"baum":
				root.add_child(_mi(_cyl(0.35, 0.55, 5.0), _mat("bark"), Vector3(0, 2.5, 0)))
				var sp := SphereMesh.new()
				sp.radius = 3.0
				sp.height = 5.5
				sp.radial_segments = 10
				sp.rings = 6
				root.add_child(_mi(sp, _mat("leaf"), Vector3(0, 7.0, 0)))
				root.add_child(_mi(sp, _mat("leaf"), Vector3(1.2, 9.4, 0.4), Vector3.ZERO, Vector3(0.7, 0.7, 0.7)))
				root.add_child(_mi(sp, _mat("leaf"), Vector3(-1.0, 8.6, -0.8), Vector3.ZERO, Vector3(0.75, 0.75, 0.75)))
			"hochhaus":
				root.add_child(_mi(_box(Vector3(18, 60, 18)), _mat("window"), Vector3(0, 30, 0)))
				root.add_child(_mi(_box(Vector3(18.4, 0.3, 0.3)), _mat("neon_c"), Vector3(0, 60.1, -9.1)))
				var sp := SphereMesh.new()
				sp.radius = 0.5
				sp.height = 1.0
				root.add_child(_mi(sp, _mat("red"), Vector3(0, 61, 0)))
	if c.get("solid", false):
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = float(c.r)
		cyl.height = float(c.h)
		cs.shape = cyl
		cs.position.y = float(c.h) * 0.5
		body.add_child(cs)
		root.add_child(body)
	for g in root.find_children("*", "GeometryInstance3D", true, false):
		if float(c.h) < 3.0:
			(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


# Waffensäule wie im Spiel: schillernde Lichtsäule mit zwei springenden Ringen
static func _pillar() -> Node3D:
	var n := Node3D.new()
	var beam := CylinderMesh.new()
	beam.top_radius = 0.9
	beam.bottom_radius = 0.9
	beam.height = 7.0
	beam.cap_top = false
	beam.cap_bottom = false
	var bm := ShaderMaterial.new()
	var bs := Shader.new()
	bs.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
void fragment() {
	vec3 c = 0.5 + 0.5 * cos(6.2832 * (UV.x + TIME * 0.3 + vec3(0.0, 0.33, 0.67)));
	float v = 1.0 - UV.y;
	ALBEDO = c * 0.7 * pow(v, 1.5) * (0.7 + 0.3 * sin(TIME * 5.0 + UV.y * 12.0));
}
"""
	bm.shader = bs
	n.add_child(_mi(beam, bm, Vector3(0, 3.5, 0)))
	var rs := Shader.new()
	rs.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float wh = 1.0;
void vertex() {
	float u = fract(TIME * 0.35);
	float tri = 1.0 - abs(1.0 - 2.0 * u);
	VERTEX.y += wh * (-3.0 + 3.0 * tri * tri * (3.0 - 2.0 * tri)) + 3.5;
}
void fragment() {
	ALBEDO = mix(vec3(1.0), 0.5 + 0.5 * cos(6.2832 * (TIME * 0.3 + vec3(0.0, 0.33, 0.67))), 0.55) * 2.2;
}
"""
	for wh in [1.0, -1.0]:
		var tm := TorusMesh.new()
		tm.inner_radius = 1.05
		tm.outer_radius = 1.3
		tm.rings = 32
		tm.ring_segments = 6
		var rm := ShaderMaterial.new()
		rm.shader = rs
		rm.set_shader_parameter("wh", wh)
		n.add_child(_mi(tm, rm, Vector3.ZERO))
	return n


## Eintrag für eine abgelegte Deko erzeugen (Position auf der Strecke oder frei auf dem Boden)
static func place(track: AGTrack, id: String, p: Vector3) -> Dictionary:
	var c: Dictionary = CAT[id]
	var rule: String = c.rule
	var e := {"id": id, "rot": 0.0, "sc": 1.0}
	var off := track.closest_offset(p)
	var f := track.frame_at(off)
	var hw := track.width_at(off) * 0.5
	var lat := (p - f.origin).dot(f.basis.x)
	match rule:
		"onroad":
			e.merge({"mode": "track", "off": off, "lat": clampf(lat / hw, -0.8, 0.8)})
		"road":
			if absf(lat) < hw + 1.0:
				e.merge({"mode": "track", "off": off, "lat": clampf(lat / hw, -0.85, 0.85)})
			else:
				e.merge({"mode": "abs", "x": p.x, "z": p.z})
		"arch":
			e.merge({"mode": "track", "off": off})
		"side":
			e.merge({"mode": "track", "off": off, "side": 1.0 if lat >= 0.0 else -1.0})
		_:
			var q := p
			var need := hw + 3.0 + float(c.r)
			if absf(lat) < need and rule != "air":
				q = p + f.basis.x * ((need if lat >= 0.0 else -need) - lat)   # nicht auf die Fahrbahn stellen
			e.merge({"mode": "abs", "x": q.x, "z": q.z})
	return e


## Wo und wie die Deko steht (wird bei jeder Streckenänderung neu berechnet)
static func resolve(track: AGTrack, e: Dictionary) -> Transform3D:
	var c: Dictionary = CAT[e.id]
	var rule: String = c.rule
	var sc := float(e.get("sc", 1.0))
	var rot := Basis(Vector3.UP, float(e.get("rot", 0.0)))
	if str(e.get("mode", "abs")) == "track" and track.get_length() > 0.0:
		var off := float(e.off)
		var f := track.frame_at(off)
		var hw := track.width_at(off) * 0.5
		var fwd := -f.basis.z
		var fh := Vector3(fwd.x, 0, fwd.z).normalized()
		var rh := Vector3(f.basis.x.x, 0, f.basis.x.z).normalized()
		match rule:
			"road", "onroad":
				var pos := f.origin + f.basis.x * float(e.get("lat", 0.0)) * hw
				return Transform3D((f.basis * rot).scaled(Vector3.ONE * sc), pos)
			"arch":
				return Transform3D(Basis.looking_at(fh, Vector3.UP) * rot, f.origin)
			"side":
				var sd := float(e.get("side", 1.0))
				var dist := hw + 3.0 + (2.0 if e.id == "tribuene" else 0.0)
				var pos := f.origin + rh * sd * dist
				pos.y = maxf(GROUND_Y, f.origin.y - 0.6) if f.origin.y < 2.0 else GROUND_Y
				var face := Basis.looking_at(-rh * sd, Vector3.UP)
				return Transform3D((face * rot).scaled(Vector3.ONE * sc), pos)
	var p := Vector3(float(e.get("x", 0.0)), GROUND_Y, float(e.get("z", 0.0)))
	if rule == "air":
		p.y = 55.0
	# zur Strecke drehen
	var face := Basis()
	if track.get_length() > 0.0:
		var f2 := track.frame_at(track.closest_offset(p))
		var to := f2.origin - p
		to.y = 0.0
		if to.length() > 0.5:
			face = Basis.looking_at(to.normalized(), Vector3.UP)
	return Transform3D((face * rot).scaled(Vector3.ONE * sc), p)


## Deko automatisch verteilen (Knopf „Automatisch“). Gibt nur die neuen Einträge zurück, alle mit "auto": true.
## avoid = Liste von [von, bis] in Strecken-Metern (Tunnel): dort nichts neben die Fahrbahn stellen.
## keep = schon vorhandene Deko (wird nicht überdeckt).
static func auto(track: AGTrack, world: String, seed_v: int, avoid: Array, keep: Array, only: String = "", den: float = 1.0, counts: Dictionary = {}) -> Array:
	var out: Array = []
	var L := track.get_length()
	if L < 60.0:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var moon := world != "stadt"
	var in_tunnel := func(o: float) -> bool:
		for r in avoid:
			if o > float(r[0]) - 12.0 and o < float(r[1]) + 12.0:
				return true
		return false
	# Krümmung je 5 m: + = Rechtskurve
	var step := 5.0
	var n := int(L / step)
	var curv := PackedFloat32Array()
	for i in n:
		var a := -track.frame_at(i * step).basis.z
		var b := -track.frame_at(fmod(i * step + step, L)).basis.z
		var ah := Vector2(a.x, a.z).normalized()
		var bh := Vector2(b.x, b.z).normalized()
		curv.append(ah.angle_to(bh) / step)   # rad pro Meter (+ = rechts, Godot: -Z vorne, X rechts)
	var smooth := func(i: int) -> float:
		var s := 0.0
		for k in range(-2, 3):
			s += curv[posmod(i + k, n)]
		return s / 5.0
	var is_straight := func(i: int) -> bool:
		return absf(smooth.call(i)) < 0.0035
	# vorhandene Sachen (eigene Deko) als belegt merken
	var taken: Array = []   # [Vector2, Radius]
	for e in keep:
		var xf := resolve(track, e)
		taken.append([Vector2(xf.origin.x, xf.origin.z), float(CAT[e.id].r) * float(e.get("sc", 1.0))])
	var has_arch := false
	for e in keep:
		if e.id == "zielbogen":
			has_arch = true
	var add := func(e: Dictionary) -> void:
		if only != "" and e.id != only:
			return
		e["auto"] = true
		if not e.has("rot"):
			e["rot"] = 0.0
		if not e.has("sc"):
			e["sc"] = 1.0
		out.append(e)
		var xf := resolve(track, e)
		taken.append([Vector2(xf.origin.x, xf.origin.z), float(CAT[e.id].r) * float(e.sc)])
	var free_at := func(p: Vector2, r: float) -> bool:
		for t in taken:
			if (t[0] as Vector2).distance_to(p) < r + float(t[1]) + 2.0:
				return false
		return true
	# 1) Zielbogen
	if not has_arch:
		add.call({"id": "zielbogen", "mode": "track", "off": 6.0})
	# 2) Geraden finden: [Start-Index, Länge in Schritten]
	var straights: Array = []
	var i0 := -1
	for i in n + 1:
		var st: bool = i < n and is_straight.call(i)
		if st and i0 < 0:
			i0 = i
		elif not st and i0 >= 0:
			if (i - i0) * step >= 50.0:
				straights.append([i0, i - i0])
			i0 = -1
	var sorted_st := straights.duplicate()
	sorted_st.sort_custom(func(x, y): return int(x[1]) > int(y[1]))
	# Anzahl je Typ: fester Wert vom Regler (counts) oder Grundmenge × Dichte (den)
	var cnt := func(id: String, base: float) -> int:
		if counts.has(id):
			return maxi(0, int(counts[id]))
		return maxi(0, int(round(base * den)))
	# Kurven finden: [Anfang, Ende, innen (+1 rechts / -1 links), Stärke]
	var curves_l: Array = []
	var ci := 0
	while ci < n:
		var c0: float = smooth.call(ci)
		if absf(c0) < 0.008:
			ci += 1
			continue
		var cj := ci
		var strength := 0.0
		while cj < n and absf(float(smooth.call(cj))) >= 0.006:
			strength += absf(float(smooth.call(cj)))
			cj += 1
		curves_l.append([ci, cj, 1.0 if c0 > 0.0 else -1.0, strength])
		ci = cj + 1
	# 3) Boost-Felder: zuerst auf der Ideallinie am Kurvenausgang (außen raus beschleunigen – die Linie geht vom
	#    Scheitel innen nach außen), stärkste Kurven zuerst; der Rest zufällig auf Geraden
	var nb: int = cnt.call("boostpad", clampf(L / 250.0, 2.0, 6.0))
	# Abstände (John): gleiche Sorte nicht zu dicht (Boost ≥ 40 m, Säulen ≥ 60 m – wird bei sehr vielen auf einer
	# kurzen Strecke etwas enger), Boost und Säule nicht auf derselben Stelle (≥ 20 m); auch zu selbst gesetzten
	var bz: Array = []
	var wzl: Array = []
	for e in keep:
		if str(e.id) == "boostpad":
			bz.append(float(e.get("off", 0.0)))
		elif str(e.id) == "waffe":
			wzl.append(float(e.get("off", 0.0)))
	var cdist := func(a: float, b: float) -> float:
		return absf(wrapf(a - b, -L * 0.5, L * 0.5))
	var gap_b := minf(40.0, L / float(maxi(1, nb)) * 0.6)
	var far_enough := func(o: float) -> bool:
		if o <= 30.0 or o >= L - 15.0:
			return false
		for q in bz:
			if cdist.call(o, float(q)) < gap_b:
				return false
		for q in wzl:
			if cdist.call(o, float(q)) < 20.0:
				return false
		return true
	var by_str := curves_l.duplicate()
	by_str.sort_custom(func(x, y): return float(x[3]) > float(y[3]))
	for cv in by_str:
		if bz.size() >= nb:
			break
		var o := float(cv[1]) * step + 6.0
		if far_enough.call(o):
			bz.append(o)
			add.call({"id": "boostpad", "mode": "track", "off": o, "lat": -float(cv[2]) * 0.5})
	var tries_b := 0
	while bz.size() < nb and tries_b < 200 and not sorted_st.is_empty():
		tries_b += 1
		var s0: Array = sorted_st[rng.randi_range(0, sorted_st.size() - 1)]
		var o := float(s0[0]) * step + rng.randf_range(10.0, maxf(12.0, float(s0[1]) * step - 15.0))
		if far_enough.call(o):
			bz.append(o)
			add.call({"id": "boostpad", "mode": "track", "off": o, "lat": [-0.45, 0.0, 0.45][rng.randi_range(0, 2)]})
	# 4) Waffensäulen gleichmäßig verteilt
	var wn: int = cnt.call("waffe", clampf(L / 260.0, 2.0, 6.0))
	var gap_w := minf(60.0, L / float(maxi(1, wn)) * 0.6)
	var spacing := L / float(maxi(1, wn))
	for k in wn:
		var base := L * 0.12 + float(k) * spacing
		var placed_w := false
		# um die gleichmäßige Stelle herum suchen, bis der Abstand zu allen anderen Feldern passt
		for t in 24:
			var o := fposmod(base + rng.randf_range(-0.15, 0.15) * spacing + (float(t) * 7.0 * (1.0 if t % 2 == 0 else -1.0)), L)
			if o < 30.0 or o > L - 15.0:
				continue
			var ok := true
			for q in wzl:
				if cdist.call(o, float(q)) < gap_w:
					ok = false
			for q in bz:
				if cdist.call(o, float(q)) < 20.0:
					ok = false
			if ok:
				wzl.append(o)
				add.call({"id": "waffe", "mode": "track", "off": o, "lat": [-0.5, 0.0, 0.5][rng.randi_range(0, 2)]})
				placed_w = true
				break
		if not placed_w:
			continue
	# 5) Kurven: Kegel/Tonnen innen am Scheitel, außen Werbetafel (Stadt) oder Lampe
	var per_curve := clampi(int(round(3.0 * den)), 1, 6)
	for key in ["kegel", "tonne"]:
		if counts.has(key) and not curves_l.is_empty():
			per_curve = clampi(int(ceil(float(counts[key]) / float(curves_l.size()))), 0, 8)
	var curves := 0
	for cv in curves_l:
		var o_mid := float((int(cv[0]) + int(cv[1])) / 2) * step
		var inner := float(cv[2])
		if in_tunnel.call(o_mid) or o_mid <= 20.0:
			continue
		curves += 1
		for q in per_curve:
			var oq := o_mid + (float(q) - float(per_curve - 1) * 0.5) * 5.0
			var cid := "kegel" if (curves % 2 == 0 or not moon) else "tonne"
			if only in ["kegel", "tonne"]:
				cid = only
			add.call({"id": cid, "mode": "track", "off": oq, "lat": 0.9 * inner})
		var oid := "werbetafel" if not moon else "lampe"
		if only in ["werbetafel", "lampe"]:
			oid = only
		add.call({"id": oid, "mode": "track", "off": o_mid, "side": -inner})
	# 6) Geraden: Tribünen an den längsten, Lampen gleichmäßig auf allen Geraden
	var nt: int = cnt.call("tribuene", minf(2.0, float(sorted_st.size())))
	var trib := 0
	var trib_st := {}
	for s in sorted_st:
		if trib >= nt:
			break
		var o0 := float(s[0]) * step
		var ln := float(s[1]) * step
		if ln >= 60.0 and not in_tunnel.call(o0 + ln * 0.5) and absf(o0 + ln * 0.5 - 30.0) > 25.0:
			add.call({"id": "tribuene", "mode": "track", "off": o0 + ln * 0.5, "side": [-1.0, 1.0][rng.randi_range(0, 1)]})
			trib += 1
			trib_st[s[0]] = true
	var total := 0.0
	for s in straights:
		total += float(s[1]) * step
	var nl: int = cnt.call("lampe", total / 45.0)
	if nl > 0 and total > 0.0:
		var gap := total / float(nl)
		var acc := gap * 0.5
		var sd := 1.0
		for s in straights:
			var o0 := float(s[0]) * step
			var ln := float(s[1]) * step
			while acc < ln:
				var o := o0 + acc
				if not in_tunnel.call(o):
					add.call({"id": "lampe", "mode": "track", "off": o, "side": sd})
				sd = -sd
				acc += gap
			acc -= ln
	# 7) Boden-Objekte rund um die Strecke
	var near: Array = ["felsen", "antenne", "habitat"] if moon else ["baum", "baum", "felsen"]
	var big: Array = ["rakete", "schuessel", "habitat"] if moon else ["hochhaus", "hochhaus", "baum"]
	var count := int(round(clampf(L / 45.0, 6.0, 30.0) * den))
	if only != "":
		if str(CAT[only].rule) == "ground":
			near = [only, only, only]
			big = [only, only, only]
			count = cnt.call(only, clampf(L / 120.0, 3.0, 10.0) if float(CAT[only].h) > 20.0 else clampf(L / 50.0, 5.0, 20.0))
		else:
			count = 0
	var tries := 0
	var placed := 0
	while placed < count and tries < count * 30:
		tries += 1
		var o := rng.randf() * L
		var f := track.frame_at(o)
		var hw := track.width_at(o) * 0.5
		var is_big := rng.randf() < 0.3
		var id: String = (big if is_big else near)[rng.randi_range(0, 2)]
		var r := float(CAT[id].r)
		var dist := hw + 6.0 + r + (rng.randf_range(40.0, 140.0) if is_big else rng.randf_range(4.0, 45.0))
		var sd := 1.0 if rng.randf() < 0.5 else -1.0
		var rh := Vector3(f.basis.x.x, 0, f.basis.x.z).normalized()
		var p := f.origin + rh * sd * dist
		var p2 := Vector2(p.x, p.z)
		# nicht auf oder zu nah an irgendeinen Teil der Strecke (auch andere Abschnitte)
		var co := track.closest_offset(Vector3(p.x, 0.0, p.z))
		var cp := track.frame_at(co).origin
		if Vector2(cp.x, cp.z).distance_to(p2) < track.width_at(co) * 0.5 + r + 5.0:
			continue
		if not free_at.call(p2, r):
			continue
		var sc := rng.randf_range(0.8, 1.25) if id in ["felsen", "baum"] else 1.0
		add.call({"id": id, "mode": "abs", "x": p.x, "z": p.z, "rot": rng.randf_range(-0.3, 0.3) if id not in ["felsen", "baum"] else rng.randf() * TAU, "sc": sc})
		placed += 1
	# 8) Stadt: ein Luftschiff
	if not moon or only == "luftschiff":
		var f := track.frame_at(rng.randf() * L)
		add.call({"id": "luftschiff", "mode": "abs", "x": f.origin.x + 60.0, "z": f.origin.z + 40.0})
	return out
