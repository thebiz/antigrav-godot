extends Node3D
## Testfahrt-Szene des Streckeneditors.
## Lädt die Strecke, die der Editor beim Klick auf „Testfahrt“ abgelegt hat (user://agte_testdrive.tres),
## setzt deinen Gleiter an den gewünschten Startpunkt und misst Rundenzeiten.
## Esc = zurück in den Editor · R = auf die Strecke zurücksetzen
## Eingebettet (z. B. im Strecken-Baukasten des Spiels): data_override setzen, embedded = true,
## dann führt Esc/Zurück nicht zum Beenden, sondern sendet „closed“. Auf dem Handy gibt es Lenkknöpfe.

signal closed

const TMP_TRACK := "user://agte_testdrive.tres"
const TMP_CFG := "user://agte_testdrive.cfg"
const DEFAULT_SHIP := "res://ships/r37.glb"

var track: AGTrack
var glider: AGGlider
var cam: Camera3D
var hud: Label
var hint: Label
var msg: Label
var msg_t := 0.0

var start_offset := 0.0
var prev_off := 0.0
var lap := 0
var lap_t := 0.0
var lap_running := false
var best := -1.0
var last := -1.0
var min_y := 0.0
var _auto := false
var _shots: Array = []
var _quit_t := -1.0
var _t := 0.0
var respawns := 0

var embedded := false                 # im Spiel eingebettet statt eigenes Programm
var data_override: AGTrackData        # Strecke direkt übergeben (statt aus der Datei)
var start_override := -1.0
var skip_env := false                 # Himmel/Boden kommen von außen (Baukasten)
var _tb := {}                         # Bildschirm-Steuerung


func _ready() -> void:
	if not skip_env:
		_build_env()
	var data: AGTrackData
	var ship_path := DEFAULT_SHIP
	var cfg := ConfigFile.new()
	if cfg.load(TMP_CFG) == OK:
		start_offset = float(cfg.get_value("drive", "start_offset", 0.0))
		ship_path = str(cfg.get_value("drive", "ship", DEFAULT_SHIP))
	if data_override:
		data = data_override
		ship_path = DEFAULT_SHIP
		start_offset = maxf(0.0, start_override)
	elif ResourceLoader.exists(TMP_TRACK):
		data = ResourceLoader.load(TMP_TRACK, "", ResourceLoader.CACHE_MODE_IGNORE) as AGTrackData
	if data == null:
		data = AGTrackData.create_default()
	track = AGTrack.new()
	track.name = "Track"
	track.data = data
	add_child(track)   # baut Fahrbahn, Kollision und Objekte sofort

	min_y = INF
	for i in data.point_count():
		min_y = minf(min_y, data.curve.get_point_position(i).y)
	if min_y == INF:
		min_y = 0.0
	if not skip_env:
		_build_ground(min_y - 25.0)
	else:
		min_y = minf(min_y, -0.6)

	glider = AGGlider.new()
	glider.name = "Glider"
	if ResourceLoader.exists(ship_path):
		glider.model_scene = load(ship_path)
	add_child(glider)
	glider.respawn_requested.connect(_respawn)
	glider.place(track.global_frame_at(start_offset))
	prev_off = start_offset
	lap_running = start_offset < 1.0   # am Start: Runde läuft sofort; sonst ab der ersten Zieldurchfahrt

	cam = Camera3D.new()
	cam.fov = 70.0
	cam.far = 4000.0
	add_child(cam)
	cam.make_current()
	_cam_snap()

	_build_hud()
	_say("Testfahrt: %s" % data.track_name)

	# nur für automatische Tests: AGTE_AUTO=1 fährt selbst, AGTE_SHOTS=t1,t2… speichert Bilder, AGTE_QUIT=t beendet
	_auto = OS.get_environment("AGTE_AUTO") != ""
	if OS.get_environment("AGTE_SHOTS") != "":
		for s in OS.get_environment("AGTE_SHOTS").split(","):
			_shots.append(float(s))
	if OS.get_environment("AGTE_QUIT") != "":
		_quit_t = float(OS.get_environment("AGTE_QUIT"))


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE:
		_leave()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_leave()   # Android-Zurück


func _leave() -> void:
	if embedded:
		closed.emit()
	else:
		get_tree().quit()   # zurück in den Editor


func _physics_process(dt: float) -> void:
	_t += dt
	if _auto:
		_autopilot()
	var off := track.closest_offset(track.to_local(glider.global_position))
	var L := track.get_length()
	# Runden zählen (nur Rundkurs): Ziellinie vorwärts überquert
	if track.is_closed() and L > 0.0:
		if prev_off > L * 0.75 and off < L * 0.25:
			if lap_running:
				last = lap_t
				if best < 0.0 or lap_t < best:
					best = lap_t
					_say("Neue Bestzeit: %s" % _fmt(best))
				else:
					_say("Runde: %s" % _fmt(lap_t))
			lap += 1
			lap_t = 0.0
			lap_running = true
		elif prev_off < L * 0.25 and off > L * 0.75:
			lap_running = false   # rückwärts über die Linie: Runde ungültig
	elif not track.is_closed() and L > 0.0 and off >= L - 2.0 and lap_running:
		last = lap_t
		if best < 0.0 or lap_t < best:
			best = lap_t
		_say("Ziel! %s" % _fmt(lap_t))
		lap_running = false
	prev_off = off
	if lap_running:
		lap_t += dt
	if glider.global_position.y < min_y - 60.0:
		_respawn()


func _process(dt: float) -> void:
	_cam_follow(dt)
	if not _tb.is_empty():
		var l: bool = (_tb.l as TouchScreenButton).is_pressed()
		var r: bool = (_tb.r as TouchScreenButton).is_pressed()
		var b: bool = (_tb.b as TouchScreenButton).is_pressed()
		glider.ext_input = {"thr": 0.0 if b else 1.0, "brk": 1.0 if b else 0.0, "steer": (1.0 if r else 0.0) - (1.0 if l else 0.0)}
		for k in ["l", "r", "b"]:
			(_tb["v" + k] as Panel).modulate.a = 1.0 if (_tb[k] as TouchScreenButton).is_pressed() else 0.55
	var kmh := absf(glider.speed) * 3.6
	hud.text = "%d km/h%s\nRunde %d   %s\nLetzte %s   Beste %s" % [
		roundi(kmh), "   BOOST" if glider.boost_t > 0.0 else "",
		maxi(lap, 1), _fmt(lap_t) if lap_running else "–:––.–",
		_fmt(last), _fmt(best)]
	msg_t -= dt
	msg.modulate.a = clampf(msg_t, 0.0, 1.0)
	if not _shots.is_empty() and _t >= float(_shots[0]):
		var p := "/tmp/agte_%s.png" % str(_shots[0])
		get_viewport().get_texture().get_image().save_png(p)
		_shots.pop_front()
	if _quit_t > 0.0 and _t >= _quit_t:
		print("AGTE lap=", lap, " best=", best, " last=", last, " off=", prev_off, " speed=", glider.speed, " respawns=", respawns)
		get_tree().quit()


func _fmt(t: float) -> String:
	if t < 0.0:
		return "–:––.–"
	return "%d:%04.1f" % [int(t) / 60, fmod(t, 60.0)]


func _say(s: String) -> void:
	msg.text = s
	msg_t = 2.5


# zurück an den Startpunkt der Testfahrt, Rundenzeit von vorn
func _restart() -> void:
	glider.place(track.global_frame_at(start_offset))
	prev_off = start_offset
	lap = 0
	lap_t = 0.0
	lap_running = start_offset < 1.0
	_cam_snap()
	_say("Nochmal!")


func _respawn() -> void:
	respawns += 1
	var off := track.closest_offset(track.to_local(glider.global_position))
	glider.place(track.global_frame_at(off))
	prev_off = off
	_cam_snap()


# Selbstfahrer für Tests: peilt einen Punkt ein Stück voraus auf der Mittellinie an
func _autopilot() -> void:
	var off := track.closest_offset(track.to_local(glider.global_position))
	var tgt := track.to_global(track.point_on_track(off + 18.0 + absf(glider.speed) * 0.4, 0.0, 0.8))
	var to := tgt - glider.global_position
	var fwd := -glider.global_transform.basis.z
	var right := glider.global_transform.basis.x
	var ang := atan2(to.dot(right), to.dot(fwd))
	# vor Kurven Gas weg: Richtungsänderung der Strecke 40 m voraus
	var a := -track.frame_at(off).basis.z
	var b := -track.frame_at(off + 40.0).basis.z
	var bend := a.angle_to(b)
	var vt := lerpf(72.0, 38.0, clampf(bend / 0.9, 0.0, 1.0))
	glider.set_meta("autopilot", {"thr": 1.0 if glider.speed < vt else 0.0, "steer": clampf(ang * 2.5, -1.0, 1.0)})


func _cam_target() -> Transform3D:
	var gb := glider.global_transform.basis
	var fwd := -gb.z
	var up := glider.up_dir
	var pos := glider.global_position - fwd * 7.8 + up * 2.7
	var look := glider.global_position + fwd * 8.0 + up * 0.8
	return Transform3D(Basis.looking_at(look - pos, up.lerp(Vector3.UP, 0.35).normalized()), pos)


func _cam_snap() -> void:
	if cam:
		cam.global_transform = _cam_target()


func _cam_follow(dt: float) -> void:
	var t := _cam_target()
	var k := clampf(dt * 7.0, 0.0, 1.0)
	cam.global_position = cam.global_position.lerp(t.origin, k)
	cam.global_basis = cam.global_basis.slerp(t.basis.orthonormalized(), k)
	var f := 70.0 + clampf(absf(glider.speed) - 30.0, 0.0, 70.0) * 0.22 + (6.0 if glider.boost_t > 0.0 else 0.0)
	cam.fov = lerpf(cam.fov, f, k)
	if glider.wall_hit > 0.0:
		cam.global_position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.06


func _build_env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.05, 0.07, 0.16)
	sm.sky_horizon_color = Color(0.55, 0.38, 0.32)
	sm.ground_bottom_color = Color(0.02, 0.02, 0.04)
	sm.ground_horizon_color = Color(0.3, 0.22, 0.22)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.45, 0.35, 0.38)
	env.fog_density = 0.0012
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, -35.0, 0.0)
	sun.light_color = Color(1.0, 0.86, 0.7)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0
	add_child(sun)


func _build_ground(y: float) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(6000, 6000)
	mi.mesh = pm
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 g = abs(fract(wp.xz / 20.0) - 0.5);
	float l = smoothstep(0.5 - fwidth(wp.x / 20.0) * 1.5, 0.5, max(g.x, g.y));
	ALBEDO = vec3(0.035, 0.04, 0.055) + vec3(0.1, 0.35, 0.45) * l * 0.5;
	ROUGHNESS = 0.9;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mi.material_override = mat
	mi.position = Vector3(0, y, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_hud() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	hud = Label.new()
	hud.position = Vector2(24, 18)
	hud.add_theme_font_size_override("font_size", 24)
	hud.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hud.add_theme_constant_override("outline_size", 6)
	cl.add_child(hud)
	hint = Label.new()
	hint.text = "W/S Gas/Bremse · A/D lenken · Q/E Luftbremse · R zurücksetzen · Esc zurück zum Editor"
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hint.add_theme_constant_override("outline_size", 5)
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -34
	hint.offset_left = 24
	cl.add_child(hint)
	msg = Label.new()
	msg.add_theme_font_size_override("font_size", 34)
	msg.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	msg.add_theme_constant_override("outline_size", 8)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.anchor_left = 0.0
	msg.anchor_right = 1.0
	msg.offset_top = 120
	cl.add_child(msg)
	if embedded:
		hud.add_theme_font_size_override("font_size", 34)
		hud.position = Vector2(24, 150)
		hint.text = "Gas geht von selbst · links/rechts lenken · Bremse in der Mitte"
		hint.add_theme_font_size_override("font_size", 22)
		hint.offset_top = -330
		var back := Button.new()
		back.text = "◀  Baukasten"
		back.add_theme_font_size_override("font_size", 32)
		back.position = Vector2(20, 30)
		back.custom_minimum_size = Vector2(300, 96)
		back.pressed.connect(_leave)
		cl.add_child(back)
		var again := Button.new()
		again.text = "↺  Nochmal"
		again.add_theme_font_size_override("font_size", 32)
		again.custom_minimum_size = Vector2(280, 96)
		again.position = Vector2(get_viewport().get_visible_rect().size.x - 300, 30)
		again.pressed.connect(_restart)
		cl.add_child(again)
		_touch_controls(cl)


# große Lenkflächen fürs Handy (mehrere Finger gleichzeitig möglich)
func _touch_controls(cl: CanvasLayer) -> void:
	var vs := get_viewport().get_visible_rect().size
	var h := 260.0
	var y0 := vs.y - h - 30.0
	var w := vs.x * 0.36
	var defs := [["l", "◀", Vector2(20, y0), Vector2(w, h)], ["r", "▶", Vector2(vs.x - w - 20, y0), Vector2(w, h)],
		["b", "Bremse", Vector2(w + 40, y0 + 60), Vector2(vs.x - 2 * w - 80, h - 60)]]
	for d in defs:
		var pn := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.06, 0.1, 0.55)
		sb.border_color = Color(1.0, 0.62, 0.38, 0.9)
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(30)
		pn.add_theme_stylebox_override("panel", sb)
		pn.position = d[2]
		pn.size = d[3]
		pn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lb := Label.new()
		lb.text = d[1]
		lb.add_theme_font_size_override("font_size", 56 if d[0] != "b" else 30)
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lb.set_anchors_preset(Control.PRESET_FULL_RECT)
		pn.add_child(lb)
		cl.add_child(pn)
		var tb := TouchScreenButton.new()
		var rs := RectangleShape2D.new()
		rs.size = d[3]
		tb.shape = rs
		tb.position = d[2] + d[3] * 0.5
		tb.passby_press = true
		cl.add_child(tb)
		_tb[d[0]] = tb
		_tb["v" + d[0]] = pn
