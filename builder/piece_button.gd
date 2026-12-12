extends Control
## Knopf für ein Streckenteil: zeigt die echte Form des Teils als kleines Bild.
## Antippen = ans markierte Ende anstecken, Ziehen = an eine Stelle der Strecke bringen.

var builder: Node
var piece_id := ""
var _down := false
var _down_pos := Vector2.ZERO
var _poly := PackedVector2Array()


func _ready() -> void:
	custom_minimum_size = Vector2(80, 124)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = str(builder.PIECES[piece_id].name)
	_make_shape()


# Mittellinie des Teils aus derselben Geometrie wie die Strecke (Blick von oben, Nase nach oben)
func _make_shape() -> void:
	var g: Dictionary = builder._piece_geo(piece_id, {"c": Vector2i.ZERO, "h": 0, "l": 0})
	var pts: Array = [{"pos": g.E, "tan": g.tan0, "h": 0.0}]
	for s in g.segs:
		pts[pts.size() - 1]["ho"] = s.h
		pts.append({"pos": s.pos, "tan": s.tan, "h": s.h})
	_poly = PackedVector2Array()
	for k in pts.size() - 1:
		var a: Vector3 = pts[k].pos
		var d: Vector3 = pts[k + 1].pos
		var b: Vector3 = a + (pts[k].tan as Vector3) * float(pts[k].get("ho", 0.0))
		var c: Vector3 = d - (pts[k + 1].tan as Vector3) * float(pts[k + 1].h)
		for i in 9:
			var t := i / 8.0
			var u := 1.0 - t
			var p := a * u * u * u + b * 3.0 * u * u * t + c * 3.0 * u * t * t + d * t * t * t
			if k > 0 and i == 0:
				continue
			_poly.append(Vector2(p.x, p.z))


func _draw() -> void:
	var r := Rect2(Vector2(4, 4), Vector2(size.x - 8, size.x - 8))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.11, 0.16, 0.95) if not _down else Color(0.3, 0.2, 0.12, 0.95)
	sb.border_color = Color(1, 1, 1, 0.18)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	draw_style_box(sb, r)
	# Form einpassen
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for p in _poly:
		mn = mn.min(p)
		mx = mx.max(p)
	var span := maxf(mx.x - mn.x, mx.y - mn.y)
	span = maxf(span, 40.0)
	var sc := (r.size.x - 26.0) / span
	var ctr := (mn + mx) * 0.5
	var pts := PackedVector2Array()
	for p in _poly:
		pts.append(r.get_center() + (p - ctr) * sc)
	var road_w := clampf(16.0 * sc, 7.0, 16.0)
	draw_polyline(pts, Color(0.85, 0.88, 0.95), road_w + 4.0, true)
	draw_polyline(pts, Color(0.2, 0.21, 0.25), road_w, true)
	var p: Dictionary = builder.PIECES[piece_id]
	var accent := Color(1.0, 0.62, 0.3)
	if int(p.get("dl", 0)) != 0 or p.has("bump"):
		var up := int(p.get("dl", 0)) > 0 or p.has("bump")
		var cx := r.get_center()
		var tri := PackedVector2Array([cx + Vector2(0, -16 if up else 16), cx + Vector2(-13, 6 if up else -6), cx + Vector2(13, 6 if up else -6)])
		draw_colored_polygon(tri, accent)
	if str(p.kind) == "narrow":
		# Engstelle: von beiden Seiten drücken Sperren in die Fahrbahn
		var cx := r.get_center()
		for sd in [-1.0, 1.0]:
			draw_colored_polygon(PackedVector2Array([cx + Vector2(sd * 22, -16), cx + Vector2(sd * 6, 0), cx + Vector2(sd * 22, 16)]), accent)
	if p.get("dark", false):
		# Dunkeltunnel: schwarzer Bogen, Neon-Kritzel
		var cx := r.get_center()
		draw_arc(cx + Vector2(0, 10), 24, PI, TAU, 24, Color(0.25, 0.25, 0.3), 7.0, true)
		draw_line(cx + Vector2(-14, -4), cx + Vector2(-4, 4), Color(1.0, 0.3, 0.8), 3.0)
		draw_line(cx + Vector2(-4, 4), cx + Vector2(4, -6), Color(1.0, 0.3, 0.8), 3.0)
		draw_line(cx + Vector2(6, 2), cx + Vector2(14, 2), Color(0.4, 1.0, 0.5), 3.0)
	elif p.get("water", false):
		# Wasser: drei Wellenlinien
		var cx := r.get_center()
		for k in 3:
			var pts2 := PackedVector2Array()
			for q in 9:
				var x := -22.0 + q * 5.5
				pts2.append(cx + Vector2(x, -10.0 + k * 10.0 + sin(q * 1.4) * 3.0))
			draw_polyline(pts2, Color(0.35, 0.75, 1.0), 3.0, true)
	if p.get("flat", false):
		# Flachtunnel: breit und niedrig, Neonleisten quer an der Decke
		var cx := r.get_center()
		draw_polyline(PackedVector2Array([cx + Vector2(-24, 12), cx + Vector2(-24, -4), cx + Vector2(24, -4), cx + Vector2(24, 12)]), Color(0.75, 0.78, 0.85), 6.0, true)
		for k in 5:
			var x := -16.0 + k * 8.0
			draw_line(cx + Vector2(x, 0), cx + Vector2(x + 3, 0), Color(0.4, 0.95, 1.0) if k % 2 == 0 else Color(1.0, 0.3, 0.75), 3.0)
	elif p.get("tunnel", false) and not p.get("dark", false):
		var cx := r.get_center()
		draw_arc(cx + Vector2(0, 8), 20.0, PI, TAU, 16, Color(0.75, 0.78, 0.85), 6.0, true)
		draw_arc(cx + Vector2(0, 8), 17.0, PI * 1.25, PI * 1.75, 8, Color(0.4, 0.95, 1.0), 2.5, true)
	if p.get("boost", false):
		var cx := r.get_center()
		for k in 3:
			var y := cx.y + 16 - k * 13
			draw_polyline(PackedVector2Array([Vector2(cx.x - 9, y), Vector2(cx.x, y - 8), Vector2(cx.x + 9, y)]), Color(0.3, 0.95, 1.0), 4.0, true)
	if float(p.get("bank", 0.0)) > 20.0:
		draw_string(get_theme_default_font(), r.position + Vector2(6, 22), "↗", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, accent)
	# Fahrtrichtung: kleiner Pfeil am Ende
	if pts.size() >= 2:
		var e := pts[pts.size() - 1]
		var dv := (e - pts[pts.size() - 2]).normalized()
		var nv := Vector2(-dv.y, dv.x)
		draw_colored_polygon(PackedVector2Array([e + dv * 9.0, e - dv * 4.0 + nv * 7.0, e - dv * 4.0 - nv * 7.0]), Color(0.4, 1.0, 0.55))
	# Name
	var f := get_theme_default_font()
	var nm := str(p.name)
	var fs := 17
	var tw := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2((size.x - tw) * 0.5, size.y - 6), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.85))


var _swiped := false
func _row() -> ScrollContainer:
	var p := get_parent()
	while p != null:
		if p is ScrollContainer:
			return p
		p = p.get_parent()
	return null


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_down = true
			_swiped = false
			_down_pos = e.position
			if _row() != null:
				builder.fling_stop(_row())
		else:
			if _swiped and _row() != null:
				builder.fling_release(_row())
			if _down and not _swiped and e.position.distance_to(_down_pos) < 20.0 and Rect2(Vector2.ZERO, size).has_point(e.position):
				builder.add_piece(piece_id)
			_down = false
		queue_redraw()
	elif e is InputEventMouseMotion and _down:
		# in der Wisch-Reihe (tubeOut): seitlich wischen = Reihe schieben, nicht Teil ziehen
		var sc := _row()
		if sc != null:
			var dd: Vector2 = e.position - _down_pos
			if _swiped or (absf(dd.x) > 12.0 and absf(dd.x) > absf(dd.y)):
				_swiped = true
				builder.fling_move(sc, e.relative.x)


func _get_drag_data(_at: Vector2) -> Variant:
	if _row() != null:
		var dd := get_local_mouse_position() - _down_pos
		if _swiped or absf(dd.x) > absf(dd.y):
			return null   # seitlich = wischen
	_down = false
	queue_redraw()
	var pv := Control.new()
	pv.set_script(load("res://builder/piece_button.gd"))
	pv.set("builder", builder)
	pv.set("piece_id", piece_id)
	pv.size = size
	pv.modulate = Color(1, 1, 1, 0.85)
	var holder := Control.new()
	holder.add_child(pv)
	pv.position = -size * 0.5
	set_drag_preview(holder)
	return {"piece": piece_id}
