@tool
class_name AGTrackData
extends Resource
## Streckendatei für AntiGrav 3D (wird als .tres gespeichert).
## Die Form steckt in einer Curve3D: Punktposition (inkl. Höhe Y), Bézier-Anfasser und Querneigung (Tilt)
## liegen direkt in der Kurve. Die Fahrbahnbreite je Punkt liegt in „widths“ (gleiche Reihenfolge wie die Punkte).

## Wird gesendet, wenn sich ein bestimmter Punkt geändert hat (z. B. im Viewport verschoben) – Index des Punkts
signal point_touched(index: int)

## Name der Strecke (z. B. für Menüs)
@export var track_name: String = "Neue Strecke":
	set(v):
		track_name = v
		emit_changed()

## Die Streckenform: Punkte, Bézier-Anfasser, Höhe (Y) und Querneigung (Tilt)
@export var curve: Curve3D:
	set(v):
		if curve and curve.changed.is_connected(_on_curve_changed):
			curve.changed.disconnect(_on_curve_changed)
		curve = v
		_last_pos = PackedVector3Array()
		if curve:
			if curve.closed != closed:
				curve.closed = closed
			if not curve.up_vector_enabled:
				curve.up_vector_enabled = true
			curve.changed.connect(_on_curve_changed)
			_snapshot()
		emit_changed()

## Rundkurs: das Ende wird weich mit dem Anfang verbunden
@export var closed: bool = true:
	set(v):
		closed = v
		if curve and curve.closed != v:
			curve.closed = v   # löst _on_curve_changed aus
		emit_changed()

## Breite, die neue Punkte bekommen (Meter)
@export_range(4.0, 60.0, 0.5, "or_greater") var default_width: float = 14.0:
	set(v):
		default_width = v
		emit_changed()

## Höhe der Seitenbanden (Meter)
@export_range(0.0, 4.0, 0.05) var wall_height: float = 0.9:
	set(v):
		wall_height = v
		emit_changed()

## Abstand der Querschnitte des Fahrbahn-Meshes (Meter) – kleiner = runder, aber mehr Dreiecke
@export_range(0.25, 10.0, 0.25) var mesh_step: float = 1.5:
	set(v):
		mesh_step = maxf(0.25, v)
		emit_changed()

## Länge, auf der sich die Fahrbahntextur einmal wiederholt (Meter)
@export_range(1.0, 100.0, 0.5) var texture_length: float = 14.0:
	set(v):
		texture_length = maxf(1.0, v)
		emit_changed()

## Boost-Streifen und Hindernisse
@export var objects: Array[AGTrackObject] = []:
	set(v):
		for o in objects:
			if o and o.changed.is_connected(emit_changed):
				o.changed.disconnect(emit_changed)
		objects = v
		for o in objects:
			if o and not o.changed.is_connected(emit_changed):
				o.changed.connect(emit_changed)
		emit_changed()

## Eigenes Fahrbahn-Material (leer = Standard aus dem Plugin)
@export var road_material: Material:
	set(v):
		road_material = v
		emit_changed()

## Eigenes Material für Banden und Unterseite (leer = Standard)
@export var wall_material: Material:
	set(v):
		wall_material = v
		emit_changed()

## Fahrbahnbreite je Punkt (gleiche Reihenfolge wie die Kurvenpunkte; wird automatisch mitgeführt)
@export_storage var widths: PackedFloat32Array = PackedFloat32Array()

var _last_pos := PackedVector3Array()


func _init() -> void:
	if curve == null:
		var c := Curve3D.new()
		c.bake_interval = 0.5
		curve = c


func point_count() -> int:
	return curve.point_count if curve else 0


func width_of(i: int) -> float:
	if i >= 0 and i < widths.size():
		return widths[i]
	return default_width


func set_width(i: int, w: float) -> void:
	_ensure_widths()
	if i >= 0 and i < widths.size():
		widths[i] = maxf(1.0, w)
		emit_changed()


func add_object(o: AGTrackObject, at: int = -1) -> void:
	var arr := objects.duplicate()
	if at < 0 or at > arr.size():
		arr.append(o)
	else:
		arr.insert(at, o)
	objects = arr


func remove_object(i: int) -> AGTrackObject:
	if i < 0 or i >= objects.size():
		return null
	var arr := objects.duplicate()
	var o: AGTrackObject = arr[i]
	arr.remove_at(i)
	objects = arr
	return o


## Breiten-Liste an die Punktzahl anpassen und erkennen, welcher Punkt sich geändert hat.
## Wird ein Punkt im Viewport eingefügt oder gelöscht, wandert die Breite mit dem richtigen Punkt mit.
func _on_curve_changed() -> void:
	var touched := _sync_widths()
	emit_changed()
	if touched >= 0:
		point_touched.emit(touched)


func _ensure_widths() -> void:
	var n := point_count()
	if widths.size() != n:
		var old := widths.size()
		widths.resize(n)
		for i in range(old, n):
			widths[i] = default_width if old == 0 else widths[old - 1]


func _snapshot() -> void:
	_last_pos = PackedVector3Array()
	for i in point_count():
		_last_pos.append(curve.get_point_position(i))


func _sync_widths() -> int:
	var n := point_count()
	var pos := PackedVector3Array()
	for i in n:
		pos.append(curve.get_point_position(i))
	var touched := -1
	var old := widths.size()
	var snap_ok := _last_pos.size() == old and old > 0
	if old != n:
		if snap_ok and n > old:
			# eingefügt: erste Stelle, an der sich etwas verschoben hat
			var at := old
			for i in old:
				if not pos[i].is_equal_approx(_last_pos[i]):
					at = i
					break
			for k in n - old:
				var w := default_width
				if at > 0 and at < widths.size():
					w = 0.5 * (widths[at - 1] + widths[at])
				elif at > 0:
					w = widths[at - 1]
				elif widths.size() > 0:
					w = widths[0]
				widths.insert(at, w)
			touched = at
		elif snap_ok and n < old:
			# gelöscht: erste Stelle, die nicht mehr passt
			var at := n
			for i in n:
				if not pos[i].is_equal_approx(_last_pos[i]):
					at = i
					break
			for k in old - n:
				if at < widths.size():
					widths.remove_at(at)
			touched = mini(at, n - 1)
		else:
			_ensure_widths()
	elif _last_pos.size() == n:
		for i in n:
			if not pos[i].is_equal_approx(_last_pos[i]):
				touched = i
				break
	_last_pos = pos
	return touched


## Weiche Anfasser für alle Punkte berechnen (Catmull-Rom) – gut als Startpunkt nach dem groben Setzen
func smooth_handles(only: int = -1) -> void:
	var n := point_count()
	if n < 2:
		return
	for i in n:
		if only >= 0 and i != only:
			continue
		var p := curve.get_point_position(i)
		var a: Vector3
		var b: Vector3
		if closed:
			a = curve.get_point_position((i - 1 + n) % n)
			b = curve.get_point_position((i + 1) % n)
		else:
			a = curve.get_point_position(maxi(i - 1, 0))
			b = curve.get_point_position(mini(i + 1, n - 1))
			if i == 0:
				a = p - (b - p)
			elif i == n - 1:
				b = p + (p - a)
		var t := (b - a) / 6.0
		curve.set_point_in(i, -t)
		curve.set_point_out(i, t)


## Beispielstrecke: Rundkurs mit Hügel, Steilkurve, Senke, zwei Boost-Streifen und drei Hindernissen
static func create_default() -> AGTrackData:
	var d := AGTrackData.new()
	d.track_name = "Beispiel-Rundkurs"
	var c := Curve3D.new()
	c.bake_interval = 0.5
	c.closed = true
	# Position, Querneigung (Grad), Breite
	var pts := [
		[Vector3(0, 0, 0), 0.0, 16.0],
		[Vector3(0, 2, -140), 0.0, 16.0],
		[Vector3(40, 9, -230), 22.0, 14.0],
		[Vector3(140, 14, -250), 28.0, 14.0],
		[Vector3(220, 8, -170), 14.0, 15.0],
		[Vector3(230, 0, -60), 8.0, 13.0],
		[Vector3(170, -5, 30), 18.0, 14.0],
		[Vector3(70, -2, 70), 10.0, 15.0],
	]
	var ws := PackedFloat32Array()
	for p in pts:
		c.add_point(p[0])
		c.set_point_tilt(c.point_count - 1, deg_to_rad(p[1]))
		ws.append(p[2])
	d.widths = ws
	d.curve = c
	d.smooth_handles()
	d.objects = [
		AGTrackObject.make(AGTrackObject.Kind.BOOST, 60.0, 0.0),
		AGTrackObject.make(AGTrackObject.Kind.OBSTACLE, 190.0, -0.45),
		AGTrackObject.make(AGTrackObject.Kind.OBSTACLE, 205.0, 0.45),
		AGTrackObject.make(AGTrackObject.Kind.BOOST, 430.0, 0.55),
		AGTrackObject.make(AGTrackObject.Kind.OBSTACLE, 560.0, 0.0),
	]
	return d
