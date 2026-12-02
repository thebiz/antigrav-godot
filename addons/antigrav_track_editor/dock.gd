@tool
extends ScrollContainer
## Dock-Panel des AntiGrav Streckeneditors (UI wird im Code gebaut – keine .tscn nötig).

var plugin: EditorPlugin

var _box: VBoxContainer
var _name_edit: LineEdit
var _file_lbl: Label
var _closed: CheckBox
var _defw: SpinBox
var _wallh: SpinBox
var _step: SpinBox
var _info: Label

var _pt_lbl: Label
var _px: SpinBox
var _py: SpinBox
var _pz: SpinBox
var _tilt: SpinBox
var _width: SpinBox
var _pt_box: Control

var _snap_pos: CheckBox
var _snap_pos_step: SpinBox
var _snap_ang: CheckBox
var _snap_ang_step: SpinBox

var _obj_list: ItemList
var _obj_box: Control
var _o_off: SpinBox
var _o_unit: OptionButton
var _o_lat_slider: HSlider
var _o_lat: SpinBox
var _o_len: SpinBox
var _o_wid: SpinBox
var _o_hgt: SpinBox
var _o_hgt_row: Control

var _from_sel: CheckBox
var _ship: OptionButton
var _ships: PackedStringArray = []

var _toast: Label
var _save_dlg: EditorFileDialog
var _open_dlg: EditorFileDialog
var _refreshing := false


func _init() -> void:
	custom_minimum_size = Vector2(280, 200)
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 6)
	add_child(_box)
	_build()


# ------------------------------------------------------------------ Aufbau der Oberfläche

func _build() -> void:
	# --- Strecke
	_header("Strecke")
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Name der Strecke"
	_name_edit.text_submitted.connect(func(t: String) -> void: _set_track({"track_name": t}, "Streckenname ändern"))
	_name_edit.focus_exited.connect(func() -> void:
		if _has() and _name_edit.text != plugin.track.data.track_name:
			_set_track({"track_name": _name_edit.text}, "Streckenname ändern"))
	_box.add_child(_name_edit)
	_file_lbl = _small("")
	_row([_btn("Neu", func() -> void: plugin.new_track(), "Neue Strecke (Beispiel-Rundkurs) in der offenen Szene anlegen"),
		_btn("Laden…", func() -> void: _open_dlg.popup_file_dialog(), "Streckendatei (.tres) laden"),
		_btn("Speichern", func() -> void: plugin.save_track(), "In die Streckendatei speichern"),
		_btn("Speichern unter…", func() -> void: ask_save_as(), "Als neue Streckendatei speichern")])
	_closed = CheckBox.new()
	_closed.text = "Strecke schließen (Rundkurs)"
	_closed.toggled.connect(func(on: bool) -> void: _set_track({"closed": on}, "Rundkurs umschalten"))
	_box.add_child(_closed)
	_defw = _spin(4.0, 80.0, 0.5, " m")
	_defw.value_changed.connect(func(v: float) -> void: _set_track({"default_width": v}, "Standardbreite ändern"))
	_labeled("Breite für neue Punkte", _defw)
	_wallh = _spin(0.0, 4.0, 0.05, " m")
	_wallh.value_changed.connect(func(v: float) -> void: _set_track({"wall_height": v}, "Bandenhöhe ändern"))
	_labeled("Bandenhöhe", _wallh)
	_step = _spin(0.25, 10.0, 0.25, " m")
	_step.value_changed.connect(func(v: float) -> void: _set_track({"mesh_step": v}, "Mesh-Auflösung ändern"))
	_labeled("Mesh-Abstand", _step)
	_info = _small("")
	var ep := _btn("Punkte im Viewport bearbeiten", func() -> void: plugin.edit_points_in_viewport(),
		"Wählt den Path3D der Strecke aus. Oben im 3D-Viewport erscheinen dann die Kurven-Werkzeuge: Punkte verschieben, Punkt hinzufügen, Bézier-Anfasser ziehen (Shift = Anfasser beider Seiten gemeinsam).")
	_box.add_child(ep)
	_small("Tipp: Im Viewport ziehst du Punkte und Anfasser wie mit dem Zeichenstift. Der zuletzt bewegte Punkt wird hier automatisch ausgewählt.")

	# --- Punkte
	_header("Punkte")
	var nav := HBoxContainer.new()
	nav.add_child(_btn("◀", func() -> void: plugin.select_point(plugin.sel - 1), "Vorheriger Punkt"))
	_pt_lbl = Label.new()
	_pt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pt_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(_pt_lbl)
	nav.add_child(_btn("▶", func() -> void: plugin.select_point(plugin.sel + 1), "Nächster Punkt"))
	_box.add_child(nav)
	_row([_btn("+ Am Ende", func() -> void: plugin.add_point(-1), "Neuen Punkt hinten anhängen"),
		_btn("+ Danach", func() -> void: plugin.add_point(plugin.sel), "Neuen Punkt genau auf der Kurve nach dem ausgewählten einfügen"),
		_btn("Löschen", func() -> void: plugin.delete_point(plugin.sel), "Ausgewählten Punkt löschen")])
	var pb := VBoxContainer.new()
	_box.add_child(pb)
	_pt_box = pb
	_px = _spin(-100000, 100000, 0.1, " m")
	_pz = _spin(-100000, 100000, 0.1, " m")
	_py = _spin(-10000, 10000, 0.1, " m")
	_tilt = _spin(-180, 180, 0.5, "°")
	_width = _spin(1.0, 200.0, 0.1, " m")
	_px.value_changed.connect(func(v: float) -> void: _set_pos(0, v))
	_py.value_changed.connect(func(v: float) -> void: _set_pos(1, v))
	_pz.value_changed.connect(func(v: float) -> void: _set_pos(2, v))
	_tilt.value_changed.connect(func(v: float) -> void:
		if not _refreshing and _has():
			plugin.set_point_values(plugin.sel, {"tilt": deg_to_rad(v)}, "Querneigung ändern"))
	_width.value_changed.connect(func(v: float) -> void:
		if not _refreshing and _has():
			plugin.set_point_values(plugin.sel, {"width": v}, "Fahrbahnbreite ändern"))
	_labeled("Höhe (Y)", _py, pb)
	_labeled("Querneigung (+ rechts)", _tilt, pb)
	_labeled("Fahrbahnbreite", _width, pb)
	_labeled("Position X", _px, pb)
	_labeled("Position Z", _pz, pb)
	_tilt.tooltip_text = "Plus = rechte Seite tiefer (für Rechtskurven), Minus = linke Seite tiefer (für Linkskurven)"
	_row([_btn("Anfasser glätten", func() -> void: plugin.smooth_handles(plugin.sel), "Bézier-Anfasser dieses Punkts weich ausrichten"),
		_btn("Alle glätten", func() -> void: plugin.smooth_handles(-1), "Alle Anfasser weich ausrichten (Catmull-Rom)")], pb)
	_row([_btn("Neigung automatisch", func() -> void: plugin.auto_tilts(), "Querneigung aller Punkte aus der Kurvenstärke vorschlagen (Rückgängig mit Strg+Z)")], pb)

	# --- Raster
	_header("Raster")
	_snap_pos = CheckBox.new()
	_snap_pos.text = "Positionen einrasten"
	_snap_pos.toggled.connect(func(_on: bool) -> void: _apply_snap_steps())
	_snap_pos_step = _spin(0.1, 100.0, 0.1, " m")
	_snap_pos_step.value = 1.0
	_snap_pos_step.value_changed.connect(func(_v: float) -> void: _apply_snap_steps())
	_row([_snap_pos, _snap_pos_step])
	_snap_ang = CheckBox.new()
	_snap_ang.text = "Winkel einrasten"
	_snap_ang.toggled.connect(func(_on: bool) -> void: _apply_snap_steps())
	_snap_ang_step = _spin(0.5, 90.0, 0.5, "°")
	_snap_ang_step.value = 5.0
	_snap_ang_step.value_changed.connect(func(_v: float) -> void: _apply_snap_steps())
	_row([_snap_ang, _snap_ang_step])

	# --- Objekte
	_header("Objekte")
	_obj_list = ItemList.new()
	_obj_list.custom_minimum_size = Vector2(0, 130)
	_obj_list.item_selected.connect(func(i: int) -> void: plugin.select_object(i))
	_obj_list.item_activated.connect(func(i: int) -> void: plugin.inspect_object(i))
	_box.add_child(_obj_list)
	_row([_btn("+ Boost", func() -> void: plugin.add_object(AGTrackObject.Kind.BOOST), "Boost-Streifen hinzufügen"),
		_btn("+ Hindernis", func() -> void: plugin.add_object(AGTrackObject.Kind.OBSTACLE), "Hindernis hinzufügen"),
		_btn("Löschen", func() -> void: plugin.delete_object(plugin.obj_sel), "Ausgewähltes Objekt löschen"),
		_btn("Inspector", func() -> void: plugin.inspect_object(plugin.obj_sel), "Objekt im Inspector öffnen")])
	var ob := VBoxContainer.new()
	_box.add_child(ob)
	_obj_box = ob
	_o_off = _spin(0.0, 100000.0, 0.5, "")
	_o_off.value_changed.connect(func(v: float) -> void: _set_obj({"offset": v}))
	_o_unit = OptionButton.new()
	_o_unit.add_item("Meter")
	_o_unit.add_item("Prozent")
	_o_unit.item_selected.connect(func(i: int) -> void: _switch_unit(i == 1))
	var offrow := HBoxContainer.new()
	_o_off.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	offrow.add_child(_o_off)
	offrow.add_child(_o_unit)
	_labeled("Position entlang", offrow, ob)
	_o_lat_slider = HSlider.new()
	_o_lat_slider.min_value = -1.0
	_o_lat_slider.max_value = 1.0
	_o_lat_slider.step = 0.01
	_o_lat_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_o_lat_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_o_lat = _spin(-1.0, 1.0, 0.01, "")
	_o_lat.custom_minimum_size.x = 70
	_o_lat_slider.value_changed.connect(func(v: float) -> void:
		if not _refreshing:
			_o_lat.set_value_no_signal(v)
			_set_obj({"lateral": v}))
	_o_lat.value_changed.connect(func(v: float) -> void:
		if not _refreshing:
			_o_lat_slider.set_value_no_signal(v)
			_set_obj({"lateral": v}))
	var latrow := HBoxContainer.new()
	latrow.add_child(_o_lat_slider)
	latrow.add_child(_o_lat)
	_labeled("Seitlich (−1 … 1)", latrow, ob)
	_o_len = _spin(0.5, 200.0, 0.1, " m")
	_o_len.value_changed.connect(func(v: float) -> void: _set_obj({"length": v}))
	_labeled("Länge", _o_len, ob)
	_o_wid = _spin(0.5, 60.0, 0.1, " m")
	_o_wid.value_changed.connect(func(v: float) -> void: _set_obj({"width": v}))
	_labeled("Breite", _o_wid, ob)
	_o_hgt = _spin(0.2, 20.0, 0.1, " m")
	_o_hgt.value_changed.connect(func(v: float) -> void: _set_obj({"height": v}))
	_o_hgt_row = _labeled("Höhe", _o_hgt, ob)

	# --- Testfahrt
	_header("Testfahrt")
	var go := _btn("▶  Testfahrt", func() -> void: plugin.test_drive(_from_sel.button_pressed), "Strecke sofort mit deinem Gleiter fahren – ohne Speichern")
	go.custom_minimum_size.y = 40
	go.add_theme_font_size_override("font_size", 18)
	_box.add_child(go)
	_from_sel = CheckBox.new()
	_from_sel.text = "Ab ausgewähltem Punkt starten"
	_box.add_child(_from_sel)
	_ship = OptionButton.new()
	_scan_ships()
	_labeled("Gleiter", _ship)
	_small("Esc beendet die Testfahrt · R setzt zurück auf die Strecke · W/S/A/D bzw. Pfeiltasten, Q/E Luftbremse")

	_toast = _small("")
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# Dateidialoge
	_save_dlg = EditorFileDialog.new()
	_save_dlg.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	_save_dlg.access = EditorFileDialog.ACCESS_RESOURCES
	_save_dlg.add_filter("*.tres", "Streckendatei")
	_save_dlg.current_dir = "res://tracks"
	_save_dlg.file_selected.connect(func(p: String) -> void: plugin.save_track(p))
	add_child(_save_dlg)
	_open_dlg = EditorFileDialog.new()
	_open_dlg.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_open_dlg.access = EditorFileDialog.ACCESS_RESOURCES
	_open_dlg.add_filter("*.tres, *.res", "Streckendatei")
	_open_dlg.current_dir = "res://tracks"
	_open_dlg.file_selected.connect(func(p: String) -> void: plugin.load_track_file(p))
	add_child(_open_dlg)
	refresh()


# ------------------------------------------------------------------ Bausteine

func _header(t: String) -> void:
	var sep := HSeparator.new()
	_box.add_child(sep)
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color(1.0, 0.62, 0.25))
	_box.add_child(l)


func _small(t: String, parent: Control = null) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 12)
	l.modulate = Color(1, 1, 1, 0.7)
	(parent if parent else _box).add_child(l)
	return l


func _btn(t: String, f: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.pressed.connect(f)
	return b


func _row(items: Array, parent: Control = null) -> HBoxContainer:
	var h := HBoxContainer.new()
	for it in items:
		(it as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(it)
	(parent if parent else _box).add_child(h)
	return h


func _spin(mn: float, mx: float, st: float, suffix: String) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = mn
	s.max_value = mx
	s.step = st
	s.suffix = suffix
	s.allow_greater = true
	s.allow_lesser = true
	s.select_all_on_focus = true
	return s


func _labeled(t: String, c: Control, parent: Control = null) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = t
	l.custom_minimum_size.x = 120
	h.add_child(l)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)
	(parent if parent else _box).add_child(h)
	return h


func _scan_ships() -> void:
	_ships = PackedStringArray()
	_ship.clear()
	var d := DirAccess.open("res://ships")
	if d:
		for f in d.get_files():
			if f.get_extension() in ["glb", "gltf"]:
				_ships.append("res://ships/" + f)
		for sub in d.get_directories():
			var sd := DirAccess.open("res://ships/" + sub)
			if sd:
				for f in sd.get_files():
					if f.get_extension() in ["glb", "gltf"]:
						_ships.append("res://ships/%s/%s" % [sub, f])
	_ships.append("")   # Ersatzmodell
	for p in _ships:
		_ship.add_item(p.get_file().get_basename().to_upper() if p != "" else "Einfacher Keil")
	var r37 := _ships.find("res://ships/r37.glb")
	_ship.select(r37 if r37 >= 0 else 0)


func ship_path() -> String:
	var i := _ship.selected
	return _ships[i] if i >= 0 and i < _ships.size() else ""


# ------------------------------------------------------------------ Aktionen

func _has() -> bool:
	return plugin != null and plugin.has_track()


func _set_track(p: Dictionary, action: String) -> void:
	if _refreshing or not _has():
		return
	plugin.set_track_values(p, action)


func _set_pos(axis: int, v: float) -> void:
	if _refreshing or not _has() or plugin.sel < 0:
		return
	var p: Vector3 = plugin.track.data.curve.get_point_position(plugin.sel)
	p[axis] = v
	plugin.set_point_values(plugin.sel, {"pos": p}, "Punkt verschieben")


func _set_obj(p: Dictionary) -> void:
	if _refreshing or not _has() or plugin.obj_sel < 0:
		return
	plugin.set_object_values(plugin.obj_sel, p)


# Meter ↔ Prozent umschalten, die Stelle auf der Strecke bleibt gleich
func _switch_unit(pct: bool) -> void:
	if _refreshing or not _has() or plugin.obj_sel < 0:
		return
	var o: AGTrackObject = plugin.track.data.objects[plugin.obj_sel]
	if o.use_percent == pct:
		return
	var L: float = maxf(1.0, plugin.track.get_length())
	var m: float = plugin.track.object_offset(o)
	plugin.set_object_values(plugin.obj_sel, {"use_percent": pct, "offset": snappedf(m / L * 100.0, 0.01) if pct else roundf(m)})


func snap_pos_on() -> bool:
	return _snap_pos.button_pressed


func snap_pos_step() -> float:
	return _snap_pos_step.value


func snap_ang_on() -> bool:
	return _snap_ang.button_pressed


func snap_ang_step() -> float:
	return _snap_ang_step.value


func _apply_snap_steps() -> void:
	var ps := _snap_pos_step.value if _snap_pos.button_pressed else 0.1
	for s in [_px, _py, _pz]:
		s.step = ps
	_tilt.step = _snap_ang_step.value if _snap_ang.button_pressed else 0.5
	if _snap_pos.button_pressed and _has() and plugin.sel >= 0:
		plugin.track.snap_point(plugin.sel, ps)


func ask_save_as() -> void:
	if _has():
		var nm: String = plugin.track.data.track_name.to_snake_case().replace(" ", "_")
		_save_dlg.current_file = (nm if nm != "" else "strecke") + ".tres"
	DirAccess.make_dir_recursive_absolute("res://tracks")
	_save_dlg.popup_file_dialog()


func toast(t: String, err := false) -> void:
	_toast.text = t
	_toast.modulate = Color(1.0, 0.45, 0.4) if err else Color(0.6, 1.0, 0.7)


# ------------------------------------------------------------------ Anzeige aktualisieren

func refresh() -> void:
	_refreshing = true
	var ok: bool = _has()
	_name_edit.editable = ok
	_closed.disabled = not ok
	for c in [_defw, _wallh, _step]:
		c.editable = ok
	if ok:
		var d: AGTrackData = plugin.track.data
		if not _name_edit.has_focus():
			_name_edit.text = d.track_name
		_file_lbl.text = ("Datei: " + d.resource_path) if (d.resource_path != "" and not d.resource_path.contains("::")) else "Datei: noch nicht gespeichert (steckt in der Szene)"
		_closed.set_pressed_no_signal(d.closed)
		_defw.set_value_no_signal(d.default_width)
		_wallh.set_value_no_signal(d.wall_height)
		_step.set_value_no_signal(d.mesh_step)
	else:
		_name_edit.text = ""
		_file_lbl.text = "Keine Strecke ausgewählt. Wähle einen AGTrack-Knoten oder klicke „Neu“."
	_refreshing = false
	refresh_info()
	refresh_point()
	refresh_objects()


func refresh_info() -> void:
	if not _has():
		_info.text = ""
		return
	var d: AGTrackData = plugin.track.data
	_info.text = "Länge %.0f m · %d Punkte · %d Objekte" % [plugin.track.get_length(), d.point_count(), d.objects.size()]


func refresh_point() -> void:
	_refreshing = true
	var ok: bool = _has() and plugin.sel >= 0 and plugin.sel < plugin.track.data.point_count()
	for s in [_px, _py, _pz, _tilt, _width]:
		s.editable = ok
	if ok:
		var d: AGTrackData = plugin.track.data
		var i: int = plugin.sel
		var p := d.curve.get_point_position(i)
		_pt_lbl.text = "Punkt %d von %d · %.0f m" % [i, d.point_count(), plugin.track.point_offset(i)]
		_px.set_value_no_signal(p.x)
		_py.set_value_no_signal(p.y)
		_pz.set_value_no_signal(p.z)
		_tilt.set_value_no_signal(rad_to_deg(d.curve.get_point_tilt(i)))
		_width.set_value_no_signal(d.width_of(i))
	else:
		_pt_lbl.text = "kein Punkt"
	_refreshing = false


func refresh_objects() -> void:
	_refreshing = true
	_obj_list.clear()
	var ok: bool = _has()
	if ok:
		var objs: Array = plugin.track.data.objects
		for k in objs.size():
			var o: AGTrackObject = objs[k]
			_obj_list.add_item("%d · %s" % [k + 1, o.describe() if o else "(leer)"])
		if plugin.obj_sel >= objs.size():
			plugin.obj_sel = objs.size() - 1
		if plugin.obj_sel >= 0:
			_obj_list.select(plugin.obj_sel)
			_obj_list.ensure_current_is_visible()
	var has_o: bool = ok and plugin.obj_sel >= 0 and plugin.track.data.objects[plugin.obj_sel] != null
	_obj_box.visible = has_o
	if has_o:
		var o: AGTrackObject = plugin.track.data.objects[plugin.obj_sel]
		_o_unit.select(1 if o.use_percent else 0)
		_o_off.suffix = " %" if o.use_percent else " m"
		_o_off.max_value = 100.0 if o.use_percent else 100000.0
		_o_off.set_value_no_signal(o.offset)
		_o_lat_slider.set_value_no_signal(o.lateral)
		_o_lat.set_value_no_signal(o.lateral)
		_o_len.set_value_no_signal(o.length)
		_o_wid.set_value_no_signal(o.width)
		_o_hgt.set_value_no_signal(o.height)
		_o_hgt_row.visible = o.kind == AGTrackObject.Kind.OBSTACLE
	_refreshing = false
	refresh_info()
