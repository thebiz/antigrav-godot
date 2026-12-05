class_name AGGlider
extends CharacterBody3D
## Einfacher Antigrav-Gleiter für die Testfahrt (und als Vorlage fürs Spiel).
## Schwebt per Strahl über der Kollision der Fahrbahn, richtet sich nach der Fahrbahnneigung aus,
## klebt dadurch auch in Steilkurven, prallt an Banden und Hindernissen ab.
## Steuerung: W/↑ Gas · S/↓ Bremse · A/D bzw. ←/→ lenken · Q/E oder Shift Luftbremse (enger lenken) · R zurücksetzen
## Gamepad: linker Stick lenken, RT Gas, LT Bremse, LB/RB Luftbremse.

signal respawn_requested

@export var hover_height: float = 0.9
@export var max_speed: float = 72.0        # m/s (≈ 260 km/h)
@export var boost_speed: float = 100.0     # m/s (≈ 360 km/h)
@export var accel: float = 30.0
@export var brake: float = 48.0
@export var turn_rate: float = 1.9         # rad/s bei mittlerem Tempo
@export var grip: float = 34.0             # wie schnell seitliches Rutschen abgebaut wird
@export var model_scene: PackedScene       # optional: eigenes Schiffsmodell
@export var model_length: float = 4.4      # Modell wird auf diese Länge skaliert
@export var model_nose_plus_z: bool = true # Nase zeigt im Modell nach +Z (wie bei den AntiGrav-Schiffen)

var up_dir := Vector3.UP
var grounded := false
var boost_t := 0.0
var steer_vis := 0.0
var speed := 0.0
var wall_hit := 0.0
var ext_input := {}   # Eingaben von Bildschirmknöpfen: thr, brk, steer (−1…1), air
var air_t := 0.0
var steer_in := 0.0
var _model: Node3D
var _jets: Array[MeshInstance3D] = []


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.9
	cap.height = 3.8
	cs.shape = cap
	cs.rotation.x = PI * 0.5
	cs.position.y = 0.2
	add_child(cs)
	_model = Node3D.new()
	_model.name = "Visual"
	add_child(_model)
	_build_model()


func _build_model() -> void:
	var m: Node3D
	if model_scene:
		m = model_scene.instantiate()
	if m:
		_model.add_child(m)
		var bb := _aabb_of(m)
		var s := model_length / maxf(0.01, bb.size.z)
		m.scale = Vector3.ONE * s
		m.position = -Vector3(bb.get_center().x, bb.position.y + bb.size.y * 0.35, bb.get_center().z) * s
		if model_nose_plus_z:
			var piv := Node3D.new()
			_model.remove_child(m)
			piv.add_child(m)
			piv.rotation.y = PI
			_model.add_child(piv)
	else:
		# Ersatzmodell: flacher Keil
		var mi := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(2.4, 0.6, model_length)
		mi.mesh = pm
		mi.rotation.x = -PI * 0.5
		mi.scale = Vector3(1, 1, 0.5)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.85, 0.3, 0.2)
		mat.metallic = 0.5
		mat.roughness = 0.35
		mi.material_override = mat
		_model.add_child(mi)
	# Düsenleuchten hinten
	for sd in [-0.55, 0.55]:
		var j := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.13
		sp.height = 0.26
		j.mesh = sp
		var jm := StandardMaterial3D.new()
		jm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		jm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		jm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		jm.albedo_color = Color(0.4, 0.8, 1.0)
		j.material_override = jm
		j.position = Vector3(sd * 0.6, 0.25, model_length * 0.5 + 0.1)
		j.scale = Vector3(1, 1, 1.8)
		_model.add_child(j)
		_jets.append(j)


func _aabb_of(root: Node3D) -> AABB:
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
	return bb if not first else AABB(Vector3(-1, 0, -2), Vector3(2, 0.6, 4))


func apply_boost(t: float = 1.6) -> void:
	boost_t = maxf(boost_t, t)


func _key(a: Key, b: Key = KEY_NONE) -> bool:
	return Input.is_physical_key_pressed(a) or (b != KEY_NONE and Input.is_physical_key_pressed(b))


func _physics_process(dt: float) -> void:
	# --- Eingaben (Tastatur + Gamepad, ohne Input-Map-Einträge)
	var thr := 1.0 if _key(KEY_W, KEY_UP) else 0.0
	var brk := 1.0 if _key(KEY_S, KEY_DOWN) else 0.0
	var st := 0.0
	if _key(KEY_A, KEY_LEFT):
		st -= 1.0
	if _key(KEY_D, KEY_RIGHT):
		st += 1.0
	var air := 1.0 if (_key(KEY_Q, KEY_E) or _key(KEY_SHIFT)) else 0.0
	if Input.get_connected_joypads().size() > 0:
		var jx := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
		if absf(jx) > 0.15:
			st = clampf(st + jx, -1.0, 1.0)
		thr = maxf(thr, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT))
		brk = maxf(brk, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT))
		if Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_SHOULDER) or Input.is_joy_button_pressed(0, JOY_BUTTON_RIGHT_SHOULDER):
			air = 1.0
	if not ext_input.is_empty():
		# Bildschirmknöpfe (Handy): kommen zu Tastatur/Gamepad dazu
		thr = maxf(thr, float(ext_input.get("thr", 0.0)))
		brk = maxf(brk, float(ext_input.get("brk", 0.0)))
		st = clampf(st + float(ext_input.get("steer", 0.0)), -1.0, 1.0)
		air = maxf(air, float(ext_input.get("air", 0.0)))
	if has_meta("autopilot"):
		var ap: Dictionary = get_meta("autopilot")
		thr = ap.get("thr", 1.0)
		st = ap.get("steer", 0.0)
		brk = 0.0
	if _key(KEY_R):
		respawn_requested.emit()
	# Lenken weich einblenden: Tasten und Handy-Flächen sind nur an/aus, sonst zuckt der Gleiter
	if not has_meta("autopilot"):
		steer_in = move_toward(steer_in, st, dt * (5.0 if absf(st) > absf(steer_in) else 8.0))
		st = steer_in

	# --- Boden suchen: Strahl entlang der eigenen Hochachse
	var space := get_world_3d().direct_space_state
	var from := global_position + up_dir * 1.5
	# kurz nach dem Abheben (Kuppe) weiter nach unten suchen: die Fahrbahn „saugt“ den Gleiter wieder an
	var reach := 5.0 if air_t > 0.35 else 14.0
	var q := PhysicsRayQueryParameters3D.create(from, global_position - up_dir * reach)
	q.exclude = [get_rid()]
	q.collide_with_areas = false
	var hit := space.intersect_ray(q)
	# Banden/Wände sind kein Boden: sonst richtet sich der Gleiter an der Wand auf und bleibt hängen
	if not hit.is_empty() and (hit.normal as Vector3).dot(up_dir) < 0.55:
		hit = {}
	grounded = not hit.is_empty()
	var vn := velocity.dot(up_dir)
	if grounded:
		var n: Vector3 = hit.normal
		up_dir = up_dir.slerp(n, clampf(dt * 12.0, 0.0, 1.0)).normalized()
		var h := (from - (hit.position as Vector3)).dot(up_dir) - 1.5
		# Feder hält die Schwebehöhe; die Fahrbahn „zieht“ den Gleiter an (klebt in Steilkurven)
		vn += clampf((hover_height - h) * 70.0 - vn * 10.0, -90.0, 400.0) * dt
		air_t = 0.0 if h < hover_height + 1.5 else air_t + dt
		vn -= 6.0 * dt
		# Gefälle: Schwerkraft entlang der Fahrbahn beschleunigt bergab
		var g := Vector3.DOWN * 18.0
		velocity += (g - up_dir * g.dot(up_dir)) * dt * 0.5
	else:
		up_dir = up_dir.slerp(Vector3.UP, clampf(dt * 1.5, 0.0, 1.0)).normalized()
		velocity += Vector3.DOWN * 26.0 * dt
		vn = velocity.dot(up_dir)
		air_t += dt

	# --- Richtung: aktuelle Nase auf die Fahrbahnebene legen, lenken
	var fwd := -global_transform.basis.z
	fwd = (fwd - up_dir * fwd.dot(up_dir))
	if fwd.length_squared() < 1e-6:
		fwd = up_dir.cross(Vector3.RIGHT)
	fwd = fwd.normalized()
	var vf := velocity.dot(fwd)
	var turn := turn_rate * (0.55 + 0.45 * clampf(absf(vf) / 40.0, 0.0, 1.0)) * (1.0 + 0.6 * air)
	fwd = fwd.rotated(up_dir, -st * turn * dt).normalized()

	# --- Tempo
	var vmax := boost_speed if boost_t > 0.0 else max_speed
	var acc := accel * (2.2 if boost_t > 0.0 else 1.0)
	if vf < vmax:
		vf += thr * acc * dt
	else:
		vf = move_toward(vf, vmax, 30.0 * dt)
	vf -= brk * brake * dt * signf(vf)
	vf -= vf * 0.12 * dt * (1.0 - thr)
	if boost_t > 0.0:
		vf = maxf(vf, minf(vmax, vf + 20.0 * dt))
	boost_t = maxf(0.0, boost_t - dt)
	vf = maxf(vf, -15.0)

	# --- seitliches Rutschen abbauen (Luftbremse lässt mehr rutschen)
	var side := velocity - fwd * velocity.dot(fwd) - up_dir * velocity.dot(up_dir)
	side = side.move_toward(Vector3.ZERO, grip * (0.55 if air > 0.0 else 1.0) * dt)
	velocity = fwd * vf + side + up_dir * vn
	global_transform.basis = Basis.looking_at(fwd, up_dir)

	move_and_slide()
	wall_hit = maxf(0.0, wall_hit - dt)
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var wn := c.get_normal()
		if absf(wn.dot(up_dir)) < 0.6:
			velocity *= 0.985   # Bande: etwas Tempo kostet's
			wall_hit = 0.25
			# an der Bande entlang lenken statt hängen zu bleiben
			var f0 := -global_transform.basis.z
			var into := f0.dot(wn)
			if into < 0.0:
				var f1 := (f0 - wn * into * 1.15)
				f1 = (f1 - up_dir * f1.dot(up_dir)).normalized()
				if f1.length_squared() > 0.5:
					global_transform.basis = Basis.looking_at(f0.slerp(f1, 0.6).normalized(), up_dir)
				velocity += wn * 4.0
	speed = velocity.dot(fwd)

	# --- Optik: in die Kurve legen, Düsen
	steer_vis = lerpf(steer_vis, st, clampf(dt * 6.0, 0.0, 1.0))
	if _model:
		_model.rotation = Vector3(-0.04 * thr + 0.05 * brk, 0.0, -steer_vis * 0.35)
		_model.position.y = sin(Time.get_ticks_msec() * 0.004) * 0.05
	for j in _jets:
		j.scale = Vector3(1.0, 1.0, 1.2 + thr * 1.6 + (2.0 if boost_t > 0.0 else 0.0))
		(j.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.75, 0.3) if boost_t > 0.0 else Color(0.4, 0.8, 1.0)


## Auf die Strecke setzen: Rahmen von AGTrack.global_frame_at()
func place(frame: Transform3D) -> void:
	up_dir = frame.basis.y.normalized()
	global_transform = Transform3D(Basis.looking_at(-frame.basis.z, up_dir), frame.origin + up_dir * (hover_height + 0.3))
	velocity = Vector3.ZERO
	boost_t = 0.0
