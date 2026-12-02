@tool
extends EditorPlugin
## AntiGrav Streckeneditor – Editor-Plugin.
## Hängt ein Dock an, merkt sich die gerade ausgewählte Strecke (AGTrack) und führt alle Änderungen
## über den Godot-UndoRedo aus (Strg+Z / Strg+Y funktionieren für alles aus dem Dock).

const DockScript := preload("res://addons/antigrav_track_editor/dock.gd")
const TESTDRIVE_SCENE := "res://addons/antigrav_track_editor/testdrive/test_drive.tscn"
const TMP_TRACK := "user://agte_testdrive.tres"
const TMP_CFG := "user://agte_testdrive.cfg"

var dock: Control
var _dock_host: Control
var track: AGTrack
var sel := -1          # ausgewählter Punkt
var obj_sel := -1      # ausgewähltes Objekt


func _enter_tree() -> void:
	dock = DockScript.new()
	dock.plugin = self
	dock.name = "AntiGrav"
	if ClassDB.class_exists("EditorDock"):
		_dock_host = ClassDB.instantiate("EditorDock")
		_dock_host.set("title", "AntiGrav Strecke")
		_dock_host.set("default_slot", ClassDB.class_get_integer_constant("EditorDock", "DOCK_SLOT_RIGHT_UL"))   # rechts oben, neben dem Inspector
		_dock_host.add_child(dock)
		call("add_dock", _dock_host)
	else:
		_dock_host = dock
		add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)
	EditorInterface.get_selection().selection_changed.connect(_on_selection)
	_on_selection()


func _exit_tree() -> void:
	if EditorInterface.get_selection().selection_changed.is_connected(_on_selection):
		EditorInterface.get_selection().selection_changed.disconnect(_on_selection)
	_set_track(null)
	if _dock_host:
		if _dock_host != dock:
			call("remove_dock", _dock_host)
		else:
			remove_control_from_docks(dock)
		_dock_host.queue_free()


func _get_plugin_name() -> String:
	return "AntiGrav Streckeneditor"


# ------------------------------------------------------------------ Auswahl

func _on_selection() -> void:
	for n in EditorInterface.get_selection().get_selected_nodes():
		var t := _find_track(n)
		if t:
			_set_track(t)
			return
	# Auswahl woanders: Strecke bleibt im Dock aktiv, solange sie in der Szene ist
	if track and not is_instance_valid(track):
		_set_track(null)


func _find_track(n: Node) -> AGTrack:
	while n:
		if n is AGTrack:
			return n
		n = n.get_parent()
	return null


func _set_track(t: AGTrack) -> void:
	if track and is_instance_valid(track):
		if track.point_touched.is_connected(_on_point_touched):
			track.point_touched.disconnect(_on_point_touched)
		if track.rebuilt.is_connected(_on_rebuilt):
			track.rebuilt.disconnect(_on_rebuilt)
		track.marker_index = -1
	track = t
	if track:
		track.point_touched.connect(_on_point_touched)
		track.rebuilt.connect(_on_rebuilt)
		var n := track.data.point_count() if track.data else 0
		sel = clampi(sel, 0, n - 1) if n > 0 else -1
		obj_sel = clampi(obj_sel, -1, (track.data.objects.size() - 1) if track.data else -1)
		track.marker_index = sel
	if dock:
		dock.refresh()


func has_track() -> bool:
	return track != null and is_instance_valid(track) and track.data != null


func select_point(i: int) -> void:
	if not has_track():
		return
	var n := track.data.point_count()
	if n == 0:
		sel = -1
	else:
		sel = clampi(i, 0, n - 1)
	track.marker_index = sel
	dock.refresh()


func _on_point_touched(i: int) -> void:
	sel = i
	if dock.snap_pos_on() and has_track():
		track.call_deferred("snap_point", i, dock.snap_pos_step())
	track.marker_index = sel
	dock.refresh_point()


func _on_rebuilt() -> void:
	if dock:
		dock.refresh_point()
		dock.refresh_objects()


# Path3D-Kind auswählen: dann erscheinen die Kurven-Werkzeuge (Punkte setzen, verschieben, Anfasser ziehen)
func edit_points_in_viewport() -> void:
	if has_track() and track.path:
		EditorInterface.edit_node(track.path)


# ------------------------------------------------------------------ Strecke anlegen, laden, speichern

func new_track() -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		# keine Szene offen: neue 3D-Szene mit Strecke anlegen und öffnen
		DirAccess.make_dir_recursive_absolute("res://tracks")
		var r := Node3D.new()
		r.name = "Streckenbau"
		var t0 := AGTrack.new()
		t0.name = "Strecke"
		t0.data = AGTrackData.create_default()
		r.add_child(t0)
		t0.owner = r
		var ps := PackedScene.new()
		ps.pack(r)
		var p := _free_name("res://tracks/streckenbau", "tscn")
		ResourceSaver.save(ps, p)
		r.free()
		EditorInterface.get_resource_filesystem().scan()
		EditorInterface.open_scene_from_path(p)
		return
	var t := AGTrack.new()
	t.name = "Strecke"
	t.data = AGTrackData.create_default()
	var ur := get_undo_redo()
	ur.create_action("Neue Strecke", UndoRedo.MERGE_DISABLE, root)
	ur.add_do_method(root, "add_child", t, true)
	ur.add_do_method(self, "_own_tree", t, root)
	ur.add_do_method(EditorInterface.get_selection(), "clear")
	ur.add_do_method(EditorInterface.get_selection(), "add_node", t)
	ur.add_do_reference(t)
	ur.add_undo_method(root, "remove_child", t)
	ur.commit_action()


func _own_tree(n: Node, root: Node) -> void:
	n.owner = root
	if n is AGTrack:
		(n as AGTrack)._ensure_path()
	for c in n.get_children():
		_own_tree(c, root)


func _free_name(base: String, ext: String) -> String:
	var p := "%s.%s" % [base, ext]
	var k := 2
	while FileAccess.file_exists(p):
		p = "%s_%d.%s" % [base, k, ext]
		k += 1
	return p


func load_track_file(path: String) -> void:
	var r := ResourceLoader.load(path)
	if not r is AGTrackData:
		dock.toast("Das ist keine Streckendatei: %s" % path, true)
		return
	if not has_track() and track == null:
		new_track()
		await get_tree().process_frame
		if track == null:
			return
	var ur := get_undo_redo()
	ur.create_action("Strecke laden", UndoRedo.MERGE_DISABLE, track)
	ur.add_do_property(track, "data", r)
	ur.add_undo_property(track, "data", track.data)
	ur.add_do_method(self, "_after_data_swap")
	ur.add_undo_method(self, "_after_data_swap")
	ur.commit_action()
	dock.toast("Geladen: %s" % path)


func _after_data_swap() -> void:
	if has_track():
		track._ensure_path()
		sel = 0 if track.data.point_count() > 0 else -1
		obj_sel = -1
		track.marker_index = sel
	dock.refresh()


func save_track(path: String = "") -> void:
	if not has_track():
		return
	var d := track.data
	if path == "":
		path = d.resource_path
	if path == "" or path.contains("::"):
		dock.ask_save_as()
		return
	var err := ResourceSaver.save(d, path)
	if err != OK:
		dock.toast("Speichern fehlgeschlagen (%s)" % error_string(err), true)
		return
	d.take_over_path(path)
	EditorInterface.get_resource_filesystem().update_file(path)
	dock.toast("Gespeichert: %s" % path)
	dock.refresh()


# ------------------------------------------------------------------ Punkte (alles mit Undo/Redo)

func set_point_values(i: int, props: Dictionary, action := "Streckenpunkt ändern") -> void:
	if not has_track() or i < 0 or i >= track.data.point_count():
		return
	var old := track.get_point_props(i)
	var undo := {}
	for k in props:
		undo[k] = old[k]
	var ur := get_undo_redo()
	ur.create_action(action, UndoRedo.MERGE_ENDS, track)
	ur.add_do_method(track, "set_point_props", i, props)
	ur.add_undo_method(track, "set_point_props", i, undo)
	ur.add_do_method(self, "select_point", i)
	ur.add_undo_method(self, "select_point", i)
	ur.commit_action()


func add_point(after: int) -> void:
	if not has_track():
		return
	var d := track.data
	var c := d.curve
	var n := d.point_count()
	var props := {}
	var at := n
	if n == 0:
		props = {"pos": Vector3.ZERO, "in": Vector3(0, 0, 20), "out": Vector3(0, 0, -20), "tilt": 0.0, "width": d.default_width}
		at = 0
	elif n == 1:
		var p0 := c.get_point_position(0)
		props = {"pos": p0 + Vector3(0, 0, -60), "in": Vector3(0, 0, 20), "out": Vector3(0, 0, -20), "tilt": 0.0, "width": d.width_of(0)}
		at = 1
	elif after < 0 or (after >= n - 1 and not d.closed):
		# hinten anhängen, in Fahrtrichtung weiter
		var i := n - 1
		var f := track.frame_at(track.get_length() if not d.closed else track.point_offset(i))
		var dir := -f.basis.z
		dir.y = 0.0
		dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
		var p := c.get_point_position(i) + dir * 60.0
		props = {"pos": p, "in": -dir * 20.0, "out": dir * 20.0, "tilt": 0.0, "width": d.width_of(i)}
		at = n
	else:
		# zwischen „after“ und dem nächsten Punkt, genau auf der Kurve
		var i := after
		var j := (i + 1) % n
		var a := track.point_offset(i)
		var b := track.point_offset(j) if j != 0 else track.get_length()
		var mid := (a + b) * 0.5
		var f := track.frame_at(mid)
		var tang := -f.basis.z * (b - a) / 6.0
		var p := track.data.curve.sample_baked(mid, true)
		props = {"pos": p, "in": -tang, "out": tang,
			"tilt": lerp_angle(c.get_point_tilt(i), c.get_point_tilt(j), 0.5),
			"width": (d.width_of(i) + d.width_of(j)) * 0.5}
		at = i + 1
	if dock.snap_pos_on():
		props.pos = (props.pos as Vector3).snapped(Vector3.ONE * dock.snap_pos_step())
	var ur := get_undo_redo()
	ur.create_action("Streckenpunkt hinzufügen", UndoRedo.MERGE_DISABLE, track)
	ur.add_do_method(track, "insert_point", at, props)
	ur.add_undo_method(track, "remove_point", at)
	ur.add_do_method(self, "select_point", at)
	ur.add_undo_method(self, "select_point", after)
	ur.commit_action()


func delete_point(i: int) -> void:
	if not has_track() or i < 0 or i >= track.data.point_count():
		return
	if track.data.point_count() <= 2:
		dock.toast("Eine Strecke braucht mindestens zwei Punkte.", true)
		return
	var old := track.get_point_props(i)
	var ur := get_undo_redo()
	ur.create_action("Streckenpunkt löschen", UndoRedo.MERGE_DISABLE, track)
	ur.add_do_method(track, "remove_point", i)
	ur.add_undo_method(track, "insert_point", i, old)
	ur.add_do_method(self, "select_point", maxi(0, i - 1))
	ur.add_undo_method(self, "select_point", i)
	ur.commit_action()


func smooth_handles(only: int = -1) -> void:
	if not has_track():
		return
	var c := track.data.curve
	var ins := PackedVector3Array()
	var outs := PackedVector3Array()
	for i in c.point_count:
		ins.append(c.get_point_in(i))
		outs.append(c.get_point_out(i))
	var ur := get_undo_redo()
	ur.create_action("Anfasser glätten", UndoRedo.MERGE_DISABLE, track)
	ur.add_do_method(track.data, "smooth_handles", only)
	ur.add_do_method(track.data, "_snapshot")
	ur.add_do_method(track.data, "emit_changed")
	ur.add_undo_method(track, "set_all_handles", ins, outs)
	ur.commit_action()


func auto_tilts() -> void:
	if not has_track():
		return
	var old := track.get_all_tilts()
	var neu := track.auto_tilts()
	if dock.snap_ang_on():
		var st := deg_to_rad(dock.snap_ang_step())
		for i in neu.size():
			neu[i] = snappedf(neu[i], st)
	var ur := get_undo_redo()
	ur.create_action("Querneigung automatisch", UndoRedo.MERGE_DISABLE, track)
	ur.add_do_method(track, "set_all_tilts", neu)
	ur.add_undo_method(track, "set_all_tilts", old)
	ur.add_do_method(dock, "refresh_point")
	ur.add_undo_method(dock, "refresh_point")
	ur.commit_action()


func set_track_values(props: Dictionary, action := "Strecke ändern") -> void:
	if not has_track():
		return
	var undo := {}
	for k in props:
		undo[k] = track.data.get(k)
	var ur := get_undo_redo()
	ur.create_action(action, UndoRedo.MERGE_ENDS, track)
	ur.add_do_method(track, "set_data_props", props)
	ur.add_undo_method(track, "set_data_props", undo)
	ur.add_do_method(dock, "refresh")
	ur.add_undo_method(dock, "refresh")
	ur.commit_action()


# ------------------------------------------------------------------ Objekte

func add_object(kind: int) -> void:
	if not has_track():
		return
	var off := track.point_offset(sel) if sel >= 0 else 0.0
	if obj_sel >= 0 and obj_sel < track.data.objects.size():
		var cur: AGTrackObject = track.data.objects[obj_sel]
		off = track.object_offset(cur) + 25.0
	var o := AGTrackObject.make(kind, roundf(off), 0.0)
	var at := track.data.objects.size()
	var ur := get_undo_redo()
	ur.create_action("Objekt hinzufügen", UndoRedo.MERGE_DISABLE, track)
	ur.add_do_method(track, "add_object", o, at)
	ur.add_undo_method(track, "remove_object", at)
	ur.add_do_reference(o)
	ur.add_do_method(self, "select_object", at)
	ur.add_undo_method(self, "select_object", obj_sel)
	ur.commit_action()


func delete_object(i: int) -> void:
	if not has_track() or i < 0 or i >= track.data.objects.size():
		return
	var o: AGTrackObject = track.data.objects[i]
	var ur := get_undo_redo()
	ur.create_action("Objekt löschen", UndoRedo.MERGE_DISABLE, track)
	ur.add_do_method(track, "remove_object", i)
	ur.add_undo_method(track, "add_object", o, i)
	ur.add_undo_reference(o)
	ur.add_do_method(self, "select_object", mini(i, track.data.objects.size() - 2))
	ur.add_undo_method(self, "select_object", i)
	ur.commit_action()


func set_object_values(i: int, props: Dictionary) -> void:
	if not has_track() or i < 0 or i >= track.data.objects.size():
		return
	var o: AGTrackObject = track.data.objects[i]
	var old := o.get_props()
	var undo := {}
	for k in props:
		undo[k] = old[k]
	var ur := get_undo_redo()
	ur.create_action("Objekt ändern", UndoRedo.MERGE_ENDS, track)
	ur.add_do_method(track, "set_object_props", i, props)
	ur.add_undo_method(track, "set_object_props", i, undo)
	ur.add_do_method(self, "select_object", i)
	ur.add_undo_method(self, "select_object", i)
	ur.commit_action()


func select_object(i: int) -> void:
	obj_sel = i
	if dock:
		dock.refresh_objects()


# Objekt im Inspector öffnen (dort lassen sich alle Werte ebenfalls einstellen)
func inspect_object(i: int) -> void:
	if has_track() and i >= 0 and i < track.data.objects.size():
		EditorInterface.inspect_object(track.data.objects[i])


# ------------------------------------------------------------------ Testfahrt

func test_drive(from_selected: bool) -> void:
	if not has_track():
		dock.toast("Erst eine Strecke auswählen oder anlegen.", true)
		return
	if track.data.point_count() < 2:
		dock.toast("Die Strecke braucht mindestens zwei Punkte.", true)
		return
	# aktuelle Strecke so ablegen, wie sie gerade ist – ohne dass du speichern musst
	var copy: AGTrackData = track.data.duplicate(true)
	var err := ResourceSaver.save(copy, TMP_TRACK)
	if err != OK:
		dock.toast("Testfahrt: konnte die Strecke nicht ablegen (%s)" % error_string(err), true)
		return
	var cfg := ConfigFile.new()
	var off := 0.0
	if from_selected and sel >= 0:
		off = track.point_offset(sel)
	cfg.set_value("drive", "start_offset", off)
	cfg.set_value("drive", "ship", dock.ship_path())
	cfg.save(TMP_CFG)
	if EditorInterface.is_playing_scene():
		EditorInterface.stop_playing_scene()
	EditorInterface.play_custom_scene(TESTDRIVE_SCENE)
