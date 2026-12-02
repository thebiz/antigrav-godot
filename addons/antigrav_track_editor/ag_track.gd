@tool
class_name AGTrack
extends Node3D
## Eine befahrbare AntiGrav-Strecke aus einer AGTrackData-Datei.
## Erzeugt Fahrbahn (mit Banden, sauberen UVs), Kollision, Start-/Ziellinie, Boost-Streifen und Hindernisse.
## Funktioniert im Editor (aktualisiert sich live) und zur Laufzeit im Spiel:
##     var t := AGTrack.new()
##     t.data = load("res://tracks/meine_strecke.tres")
##     add_child(t)          # baut sofort, danach: t.frame_at(meter), t.get_length() …

signal rebuilt
signal point_touched(index: int)

## Die Streckendatei
@export var data: AGTrackData:
	set = set_data

## Kollision erzeugen (im Editor wird sie zum flüssigen Bearbeiten erst bei der Testfahrt gebaut)
@export var build_collision: bool = true

## Physik-Ebene der Fahrbahn
@export_flags_3d_physics var collision_layer: int = 1

## Unsichtbare Wand über den Banden (Meter, 0 = aus) – hält schnelle Gleiter auf der Strecke
@export_range(0.0, 20.0, 0.5) var fence_height: float = 4.0

## Ausgewählter Punkt (nur Editor-Markierung)
var marker_index: int = -1:
	set(v):
		marker_index = v
		_update_marker()

var path: Path3D
var _gen: Node3D
var _marker: MeshInstance3D
var _marker_label: Label3D
var _dirty := false
var _pt_off := PackedFloat32Array()
var _len := 0.0

const BOOST_SPEED_TIME := 1.6

static var _mat_cache := {}


func _ready() -> void:
	_ensure_path()
	if Engine.is_editor_hint():
		_queue_rebuild()
	else:
		rebuild()


func set_data(v: AGTrackData) -> void:
	if data:
		if data.changed.is_connected(_queue_rebuild):
			data.changed.disconnect(_queue_rebuild)
		if data.point_touched.is_connected(_on_touched):
			data.point_touched.disconnect(_on_touched)
	data = v
	if data:
		data.changed.connect(_queue_rebuild)
		data.point_touched.connect(_on_touched)
	if is_inside_tree():
		_ensure_path()
		if Engine.is_editor_hint():
			_queue_rebuild()
		else:
			rebuild()


func _on_touched(i: int) -> void:
	point_touched.emit(i)


# Path3D-Kind, über das man im Viewport Punkte und Anfasser zieht (teilt sich die Curve3D mit der Streckendatei)
func _ensure_path() -> void:
	if path == null or not is_instance_valid(path):
		path = get_node_or_null("Path") as Path3D
	if path == null:
		path = Path3D.new()
		path.name = "Path"
		add_child(path)
		if Engine.is_editor_hint() and is_inside_tree():
			var root := get_tree().edited_scene_root
			if root and (root == self or root.is_ancestor_of(self)):
				path.owner = root
	if data and path.curve != data.curve:
		path.curve = data.curve


func _queue_rebuild() -> void:
	if _dirty or not is_inside_tree():
		return
	_dirty = true
	rebuild.call_deferred()


# ------------------------------------------------------------------ Abfragen (auch fürs Spiel)

func get_length() -> float:
	return _len


func is_closed() -> bool:
	return data != null and data.closed


func _wrap(o: float) -> float:
	if _len <= 0.0:
		return 0.0
	if is_closed():
		return fposmod(o, _len)
	return clampf(o, 0.0, _len)


func _path_xf() -> Transform3D:
	return path.transform if path else Transform3D.IDENTITY


## Rahmen an einer Stelle der Strecke (lokal zum AGTrack-Knoten):
## origin = Fahrbahnmitte, basis.x = rechts, basis.y = oben (inkl. Querneigung), −basis.z = Fahrtrichtung
func frame_at(offset: float) -> Transform3D:
	if data == null or data.curve == null or _len <= 0.0:
		return Transform3D.IDENTITY
	var c := data.curve
	var o := _wrap(offset)
	var p := c.sample_baked(o, true)
	var d := 0.6
	var a := c.sample_baked(_wrap(o - d), true)
	var b := c.sample_baked(_wrap(o + d), true)
	if not is_closed():
		if o - d < 0.0:
			a = p
		if o + d > _len:
			b = p
	var fwd := b - a
	if fwd.length_squared() < 1e-8:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var up := c.sample_baked_up_vector(o, true)
	var right := fwd.cross(up)
	if right.length_squared() < 1e-8:
		right = fwd.cross(Vector3.UP if absf(fwd.y) < 0.99 else Vector3.RIGHT)
	right = right.normalized()
	up = right.cross(fwd).normalized()
	return _path_xf() * Transform3D(Basis(right, up, -fwd), p)


## Wie frame_at, aber in Weltkoordinaten
func global_frame_at(offset: float) -> Transform3D:
	return global_transform * frame_at(offset)


## Fahrbahnbreite an einer Stelle (weich zwischen den Punkten interpoliert)
func width_at(offset: float) -> float:
	if data == null:
		return 14.0
	var n := data.point_count()
	if n == 0 or _pt_off.size() != n:
		return data.default_width
	var o := _wrap(offset)
	var segs := n if is_closed() else n - 1
	for i in segs:
		var j := (i + 1) % n
		var a := _pt_off[i]
		var b := _pt_off[j] if j != 0 else _len
		if o >= a and o <= b:
			var t := 0.0 if b - a < 1e-4 else (o - a) / (b - a)
			return lerpf(data.width_of(i), data.width_of(j), smoothstep(0.0, 1.0, t))
	return data.width_of(0 if o < _pt_off[0] else n - 1)


## Strecken-Meter eines Kurvenpunkts
func point_offset(i: int) -> float:
	if i >= 0 and i < _pt_off.size():
		return _pt_off[i]
	return 0.0


## Nächster Strecken-Meter zu einer Position (lokal zum AGTrack-Knoten)
func closest_offset(local_pos: Vector3) -> float:
	if data == null or data.curve == null:
		return 0.0
	return data.curve.get_closest_offset(_path_xf().affine_inverse() * local_pos)


## Strecken-Meter eines Objekts (Prozent werden umgerechnet)
func object_offset(o: AGTrackObject) -> float:
	return _wrap(o.offset * _len * 0.01 if o.use_percent else o.offset)


## Position auf der Fahrbahn: Strecken-Meter, seitlich −1…1, Höhe über der Fahrbahn (lokal)
func point_on_track(offset: float, lateral: float, height: float = 0.0) -> Vector3:
	var f := frame_at(offset)
	return f.origin + f.basis.x * lateral * width_at(offset) * 0.5 + f.basis.y * height


# ------------------------------------------------------------------ Bearbeiten (für Plugin und Undo/Redo)

func get_point_props(i: int) -> Dictionary:
	var c := data.curve
	return {"pos": c.get_point_position(i), "in": c.get_point_in(i), "out": c.get_point_out(i),
		"tilt": c.get_point_tilt(i), "width": data.width_of(i)}


func set_point_props(i: int, p: Dictionary) -> void:
	var c := data.curve
	if i < 0 or i >= c.point_count:
		return
	if p.has("width"):
		data._ensure_widths()
		data.widths[i] = maxf(1.0, p.width)
	if p.has("tilt"):
		c.set_point_tilt(i, p.tilt)
	if p.has("in"):
		c.set_point_in(i, p["in"])
	if p.has("out"):
		c.set_point_out(i, p.out)
	if p.has("pos"):
		c.set_point_position(i, p.pos)
	data._snapshot()
	data.emit_changed()


func insert_point(i: int, p: Dictionary) -> void:
	var c := data.curve
	data._ensure_widths()
	i = clampi(i, 0, c.point_count)
	data.widths.insert(i, float(p.get("width", data.default_width)))
	c.add_point(p.pos, p.get("in", Vector3.ZERO), p.get("out", Vector3.ZERO), i)
	c.set_point_tilt(i, float(p.get("tilt", 0.0)))
	data._snapshot()
	data.emit_changed()


func remove_point(i: int) -> void:
	var c := data.curve
	if i < 0 or i >= c.point_count:
		return
	data._ensure_widths()
	data.widths.remove_at(i)
	c.remove_point(i)
	data._snapshot()
	data.emit_changed()


func set_all_handles(ins: PackedVector3Array, outs: PackedVector3Array) -> void:
	var c := data.curve
	for i in mini(c.point_count, ins.size()):
		c.set_point_in(i, ins[i])
		c.set_point_out(i, outs[i])
	data._snapshot()
	data.emit_changed()


func get_all_tilts() -> PackedFloat32Array:
	var r := PackedFloat32Array()
	for i in data.point_count():
		r.append(data.curve.get_point_tilt(i))
	return r


func set_all_tilts(t: PackedFloat32Array) -> void:
	for i in mini(data.point_count(), t.size()):
		data.curve.set_point_tilt(i, t[i])
	data.emit_changed()


## Querneigung aus der Kurvenkrümmung vorschlagen: enge Kurven stärker, Rechtskurve = rechts tiefer (positiv)
func auto_tilts(strength: float = 1.0, max_deg: float = 35.0) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	for i in data.point_count():
		var o := point_offset(i)
		var a := -frame_at(o - 12.0).basis.z
		var b := -frame_at(o + 12.0).basis.z
		a.y = 0.0
		b.y = 0.0
		var ang := 0.0
		if a.length() > 0.01 and b.length() > 0.01:
			ang = a.normalized().signed_angle_to(b.normalized(), Vector3.UP)   # >0 = Linkskurve
		var deg := clampf(-rad_to_deg(ang) * 1.6 * strength, -max_deg, max_deg)
		r.append(deg_to_rad(roundf(deg)))
	return r


func snap_point(i: int, step: float) -> void:
	if data == null or i < 0 or i >= data.point_count() or step <= 0.0:
		return
	var p := data.curve.get_point_position(i)
	var s := p.snapped(Vector3.ONE * step)
	if not s.is_equal_approx(p):
		data.curve.set_point_position(i, s)


func add_object(o: AGTrackObject, at: int) -> void:
	data.add_object(o, at)


func remove_object(i: int) -> void:
	data.remove_object(i)


func set_object_props(i: int, p: Dictionary) -> void:
	if i >= 0 and i < data.objects.size():
		data.objects[i].set_props(p)


func set_data_props(p: Dictionary) -> void:
	for k in p:
		data.set(k, p[k])


# ------------------------------------------------------------------ Aufbau

func rebuild() -> void:
	_dirty = false
	if not is_inside_tree():
		return
	_ensure_path()
	if _gen and is_instance_valid(_gen):
		remove_child(_gen)
		_gen.queue_free()
	_gen = Node3D.new()
	_gen.name = "_Generated"
	add_child(_gen, false, Node.INTERNAL_MODE_BACK)   # intern: wird nicht in der Szene gespeichert
	_len = 0.0
	_pt_off = PackedFloat32Array()
	if data == null or data.curve == null or data.curve.point_count < 2:
		_update_marker()
		rebuilt.emit()
		return
	var c := data.curve
	if c.closed != data.closed:
		c.closed = data.closed
	if not c.up_vector_enabled:
		c.up_vector_enabled = true   # nur setzen, wenn nötig – jedes Setzen meldet „geändert“ und würde neu bauen lassen
	_len = c.get_baked_length()
	if _len < 1.0:
		_update_marker()
		rebuilt.emit()
		return
	# Strecken-Meter jedes Punkts (für die Breiten-Interpolation)
	var prev := 0.0
	for i in c.point_count:
		var o := 0.0 if i == 0 else c.get_closest_offset(c.get_point_position(i))
		if i > 0 and o < prev:
			o = prev
		_pt_off.append(o)
		prev = o
	var mesh := _build_road()
	var mi := MeshInstance3D.new()
	mi.name = "Road"
	mi.mesh = mesh
	_gen.add_child(mi)
	_build_start_line()
	if build_collision and not Engine.is_editor_hint():
		var body := StaticBody3D.new()
		body.name = "RoadBody"
		body.collision_layer = collision_layer
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = mesh.create_trimesh_shape()
		body.add_child(cs)
		if fence_height > 0.0 and data.wall_height > 0.01:
			var fs := CollisionShape3D.new()
			fs.shape = _fence_shape()
			body.add_child(fs)
		_gen.add_child(body)
	for k in data.objects.size():
		var ob: AGTrackObject = data.objects[k]
		if ob:
			_build_object(ob, k)
	_update_marker()
	rebuilt.emit()


class _Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()

	func vert(p: Vector3, nn: Vector3, tg: Vector3, u: Vector2) -> int:
		v.append(p)
		n.append(nn)
		t.append_array([tg.x, tg.y, tg.z, 1.0])
		uv.append(u)
		return v.size() - 1

	# Viereck a-b-c-d, Vorderseite zeigt in Richtung nn (Godot: Vorderseite im Uhrzeigersinn)
	func quad(a: int, b: int, c: int, d: int, nn: Vector3) -> void:
		var fa := v[a]
		var front := (v[c] - fa).cross(v[b] - fa)
		if front.dot(nn) >= 0.0:
			idx.append_array([a, b, c, a, c, d])
		else:
			idx.append_array([a, c, b, a, d, c])

	func commit(m: ArrayMesh, mat: Material) -> void:
		if v.is_empty():
			return
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TANGENT] = t
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_INDEX] = idx
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(m.get_surface_count() - 1, mat)


func _build_road() -> ArrayMesh:
	var n := maxi(2, ceili(_len / data.mesh_step))
	var tl := data.texture_length
	if is_closed():
		tl = _len / maxf(1.0, roundf(_len / tl))   # Textur läuft nahtlos über die Ziellinie
	var wh := data.wall_height
	# Querschnitt: Segmente [x0, y0, x1, y1, Fläche]; Fläche 0 Fahrbahn, 1 Bande/Unterseite, 2 Neon links, 3 Neon rechts
	# Reihenfolge im Uhrzeigersinn (von hinten gesehen), damit die Außennormale (-dy, dx) ist
	var rings: Array = []
	for k in n + 1:
		var o := _len * float(k) / float(n)
		var f := frame_at(0.0 if (k == n and is_closed()) else o)
		rings.append([f, width_at(o) * 0.5, o])
	var surfs := [_Surf.new(), _Surf.new(), _Surf.new(), _Surf.new()]
	var lips := [0.12, 0.17, 0.55]   # Bande: Neigung innen, Neonkante, Deckelbreite
	var segs_of := func(hw: float) -> Array:
		var s := []
		for q in 4:   # Fahrbahn in 4 Streifen (gleichmäßiges Licht, gute Kollision)
			s.append([lerpf(-hw, hw, q / 4.0), 0.0, lerpf(-hw, hw, (q + 1) / 4.0), 0.0, 0, q / 4.0, (q + 1) / 4.0])
		if wh > 0.01:
			s.append([hw, 0.0, hw + lips[0], wh * 0.72, 1])
			s.append([hw + lips[0], wh * 0.72, hw + lips[1], wh, 3])
			s.append([hw + lips[1], wh, hw + lips[2], wh, 1])
			s.append([hw + lips[2], wh, hw + lips[2], -0.6, 1])
		s.append([hw + lips[2], -0.6, -hw - lips[2], -0.6, 1])
		if wh > 0.01:
			s.append([-hw - lips[2], -0.6, -hw - lips[2], wh, 1])
			s.append([-hw - lips[2], wh, -hw - lips[1], wh, 1])
			s.append([-hw - lips[1], wh, -hw - lips[0], wh * 0.72, 2])
			s.append([-hw - lips[0], wh * 0.72, -hw, 0.0, 1])
		return s
	var ring_segs: Array = []
	for k in rings.size():
		ring_segs.append(segs_of.call(rings[k][1]))
	var segs_count: int = (ring_segs[0] as Array).size()
	for si in segs_count:
		var prev_a := -1
		var prev_b := -1
		for k in rings.size():
			var f: Transform3D = rings[k][0]
			var o: float = rings[k][2]
			var sg: Array = ring_segs[k][si]
			var sid: int = sg[4]
			var p0 := Vector2(sg[0], sg[1])
			var p1 := Vector2(sg[2], sg[3])
			var d2 := p1 - p0
			var n2 := Vector2(-d2.y, d2.x).normalized()
			var nn := (f.basis.x * n2.x + f.basis.y * n2.y).normalized()
			var vtex := o / tl
			var u0: float
			var u1: float
			var tg: Vector3
			if sid == 0:
				u0 = sg[5]
				u1 = sg[6]
				tg = f.basis.x
			else:
				u0 = float(si) * 0.37   # jede Bandenfläche bekommt einen eigenen Texturstreifen
				u1 = u0 + d2.length() / tl
				tg = (f.basis.x * d2.x + f.basis.y * d2.y).normalized()
			var su: _Surf = surfs[sid]
			var a := su.vert(f * Vector3(p0.x, p0.y, 0.0), nn, tg, Vector2(u0, vtex))
			var b := su.vert(f * Vector3(p1.x, p1.y, 0.0), nn, tg, Vector2(u1, vtex))
			if prev_a >= 0:
				su.quad(prev_a, prev_b, b, a, nn)
			prev_a = a
			prev_b = b
	var m := ArrayMesh.new()
	surfs[0].commit(m, data.road_material if data.road_material else _default_mat("road"))
	surfs[1].commit(m, data.wall_material if data.wall_material else _default_mat("wall"))
	surfs[2].commit(m, _default_mat("neon_l"))
	surfs[3].commit(m, _default_mat("neon_r"))
	return m


# unsichtbare Wände links und rechts (nur Kollision)
func _fence_shape() -> ConcavePolygonShape3D:
	var faces := PackedVector3Array()
	var n := maxi(2, ceili(_len / maxf(1.0, data.mesh_step * 2.0)))
	var prev: Array = []
	for k in n + 1:
		var o := _len * float(k) / float(n)
		var f := frame_at(0.0 if (k == n and is_closed()) else o)
		var x := width_at(o) * 0.5 + 0.12
		var pts := [f * Vector3(-x, 0.0, 0.0), f * Vector3(-x, fence_height, 0.0), f * Vector3(x, 0.0, 0.0), f * Vector3(x, fence_height, 0.0)]
		if not prev.is_empty():
			for s in [0, 2]:
				faces.append_array([prev[s], prev[s + 1], pts[s + 1], prev[s], pts[s + 1], pts[s]])
		prev = pts
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	return sh


# Band, das der Fahrbahn folgt (Boost-Streifen, Ziellinie): von o0 bis o1, seitlich x0…x1, knapp über der Fahrbahn
func _ribbon(o0: float, o1: float, x0: float, x1: float, lift: float, mat: Material) -> MeshInstance3D:
	var su := _Surf.new()
	var steps := maxi(1, ceili((o1 - o0) / 1.0))
	var pa := -1
	var pb := -1
	for k in steps + 1:
		var o := lerpf(o0, o1, float(k) / steps)
		var f := frame_at(o)
		var vv := float(k) / steps
		var a := su.vert(f * Vector3(x0, lift, 0.0), f.basis.y, f.basis.x, Vector2(0.0, vv))
		var b := su.vert(f * Vector3(x1, lift, 0.0), f.basis.y, f.basis.x, Vector2(1.0, vv))
		if pa >= 0:
			su.quad(pa, pb, b, a, f.basis.y)
		pa = a
		pb = b
	var m := ArrayMesh.new()
	su.commit(m, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _build_start_line() -> void:
	var hw := width_at(0.0) * 0.5
	var o0 := 0.0 if is_closed() else 0.0
	var mi := _ribbon(o0, o0 + 3.0, -hw, hw, 0.03, _default_mat("start"))
	mi.name = "StartLine"
	_gen.add_child(mi)


func _build_object(ob: AGTrackObject, k: int) -> void:
	var off := object_offset(ob)
	var hw := width_at(off) * 0.5
	var free := maxf(0.0, hw - ob.width * 0.5 - 0.15)
	var x := ob.lateral * free
	if ob.kind == AGTrackObject.Kind.BOOST:
		var o0 := off - ob.length * 0.5
		var o1 := off + ob.length * 0.5
		if not is_closed():
			o0 = maxf(0.0, o0)
			o1 = minf(_len, o1)
		var mi := _ribbon(o0, o1, x - ob.width * 0.5, x + ob.width * 0.5, 0.05, _default_mat("boost"))
		mi.name = "Boost%d" % k
		_gen.add_child(mi)
		var ar := Area3D.new()
		ar.name = "BoostArea%d" % k
		ar.collision_layer = 0
		ar.collision_mask = 0xFFFFFFFF
		ar.monitorable = false
		ar.set_meta("ag_boost", true)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(ob.width, 3.0, ob.length)
		cs.shape = bs
		ar.add_child(cs)
		var f := frame_at(off)
		ar.transform = Transform3D(f.basis, f.origin + f.basis.x * x + f.basis.y * 1.2)
		if not Engine.is_editor_hint():
			ar.body_entered.connect(func(b: Node3D) -> void:
				if b.has_method("apply_boost"):
					b.apply_boost(BOOST_SPEED_TIME))
		_gen.add_child(ar)
	else:
		var f := frame_at(off)
		var body := StaticBody3D.new()
		body.name = "Obstacle%d" % k
		body.collision_layer = collision_layer
		body.collision_mask = 0
		body.transform = Transform3D(f.basis, f.origin + f.basis.x * x + f.basis.y * (ob.height * 0.5))
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(ob.width, ob.height, ob.length)
		cs.shape = bs
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = bs.size
		mi.mesh = bm
		mi.material_override = _default_mat("obstacle")
		body.add_child(mi)
		_gen.add_child(body)


# Markierung des ausgewählten Punkts im Editor
func _update_marker() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	if _marker == null or not is_instance_valid(_marker):
		_marker = MeshInstance3D.new()
		_marker.name = "_Marker"
		_marker.mesh = ImmediateMesh.new()
		_marker.material_override = _default_mat("marker")
		_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_marker, false, Node.INTERNAL_MODE_BACK)
		_marker_label = Label3D.new()
		_marker_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_marker_label.no_depth_test = true
		_marker_label.font_size = 64
		_marker_label.pixel_size = 0.02
		_marker_label.modulate = Color(1.0, 0.6, 0.2)
		_marker_label.outline_size = 12
		add_child(_marker_label, false, Node.INTERNAL_MODE_BACK)
	var im := _marker.mesh as ImmediateMesh
	im.clear_surfaces()
	_marker_label.visible = false
	if data == null or marker_index < 0 or marker_index >= data.point_count():
		return
	var off := point_offset(marker_index)
	var f := frame_at(off)
	var hw := width_at(off) * 0.5 + 1.0
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	# Rahmen quer über die Fahrbahn + senkrechter Strich
	var pts := [f * Vector3(-hw, 0.1, -1.5), f * Vector3(hw, 0.1, -1.5), f * Vector3(hw, 0.1, 1.5), f * Vector3(-hw, 0.1, 1.5)]
	for q in 4:
		im.surface_add_vertex(pts[q])
		im.surface_add_vertex(pts[(q + 1) % 4])
	im.surface_add_vertex(f.origin)
	im.surface_add_vertex(f.origin + f.basis.y * 6.0)
	im.surface_end()
	_marker_label.visible = true
	_marker_label.text = "P%d" % marker_index
	_marker_label.position = f.origin + f.basis.y * 7.0


# ------------------------------------------------------------------ Standard-Materialien

static func _default_mat(key: String) -> Material:
	if _mat_cache.has(key) and is_instance_valid(_mat_cache[key]):
		return _mat_cache[key]
	var m: Material
	match key:
		"road":
			var sm := ShaderMaterial.new()
			sm.shader = load("res://addons/antigrav_track_editor/shaders/road.gdshader")
			if ResourceLoader.exists("res://tex/road2_cr.png"):
				sm.set_shader_parameter("tex", load("res://tex/road2_cr.png"))
				sm.set_shader_parameter("has_tex", true)
			if ResourceLoader.exists("res://tex/road2_n.png"):
				sm.set_shader_parameter("ntex", load("res://tex/road2_n.png"))
				sm.set_shader_parameter("has_ntex", true)
			m = sm
		"wall":
			var w := StandardMaterial3D.new()
			w.albedo_color = Color(0.22, 0.23, 0.26)
			w.metallic = 0.6
			w.roughness = 0.45
			if ResourceLoader.exists("res://tex/rail_cr.png"):
				w.albedo_texture = load("res://tex/rail_cr.png")
				w.albedo_color = Color(0.8, 0.8, 0.85)
			if ResourceLoader.exists("res://tex/rail_n.png"):
				w.normal_enabled = true
				w.normal_texture = load("res://tex/rail_n.png")
			m = w
		"neon_l", "neon_r":
			var nm := StandardMaterial3D.new()
			nm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			nm.albedo_color = Color(0.3, 0.95, 1.0) if key == "neon_l" else Color(1.0, 0.3, 0.85)
			m = nm
		"start":
			var ss := ShaderMaterial.new()
			ss.shader = load("res://addons/antigrav_track_editor/shaders/start.gdshader")
			m = ss
		"boost":
			var bs := ShaderMaterial.new()
			bs.shader = load("res://addons/antigrav_track_editor/shaders/boost.gdshader")
			m = bs
		"obstacle":
			var os := ShaderMaterial.new()
			os.shader = load("res://addons/antigrav_track_editor/shaders/obstacle.gdshader")
			m = os
		"marker":
			var mk := StandardMaterial3D.new()
			mk.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mk.albedo_color = Color(1.0, 0.55, 0.15)
			mk.no_depth_test = true
			m = mk
	_mat_cache[key] = m
	return m
