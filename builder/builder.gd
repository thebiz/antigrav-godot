extends Node3D
## AntiGrav Strecken-Baukasten – wie eine Carrera-Bahn: Teile antippen oder auf die Strecke ziehen,
## sie stecken sich von selbst aneinander. Draufsicht auf einem Raster, 3D-Ansicht, Testfahrt per Knopf.
## Läuft im Spiel (Handy und PC). Gespeichert wird automatisch.

const C := 40.0          # Rastergröße (Meter je Feld)
const H := 6.0           # Höhenstufe (Meter)
const W := 16.0          # Fahrbahnbreite
const SAVE_DIR := "user://builder"
const OLD_SAVE := "user://builder/strecke1.json"   # Stand vor der Streckenliste – wird beim ersten Start zu „Strecke 1“
const INDEX_FILE := "user://builder/strecken.json"  # Streckenliste: {"cur": id, "list": [{"id", "name"}]}
const MAX_H := 300.0      # höchste Anhebung (m) – praktisch so hoch, wie man will
const MAX_BANK := 75.0   # steilste Kurvenneigung nach innen (Grad)
const RACE_VER := 5        # Stand der Rennversion – ältere Dateien baut das Spiel automatisch neu
static var auto_race := false   # vom Hauptmenü: Rennversion neu speichern und gleich losfahren
# Rennen: Streckengröße und Fahrbahnbreite stellt John im Reiter Himmel ein (Standard ×1,2: Kurven etwa wie auf dem Mond)
const RACE_FILE := "user://builder/rennen.dat"   # fertig umgerechnet fürs echte Rennen (main.gd liest das)
const DIRS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const DecoLib := preload("res://builder/deco.gd")
const SkyLib := preload("res://builder/sky.gd")

# Teile: Art, Größe, Kurvenrichtung (+1 rechts, −1 links), Querneigung (Grad), Höhenstufe, Extras
const PIECES := {
	"ziel": {"name": "Start", "kind": "straight", "n": 1},
	"gerade": {"name": "Gerade", "kind": "straight", "n": 1},
	"lang": {"name": "Lang", "kind": "straight", "n": 2},
	"kurve_l": {"name": "Kurve", "kind": "turn", "s": 1, "d": -1, "bank": 6.0},
	"kurve_r": {"name": "Kurve", "kind": "turn", "s": 1, "d": 1, "bank": 6.0},
	"bogen_l": {"name": "Bogen", "kind": "turn", "s": 2, "d": -1, "bank": 10.0},
	"bogen_r": {"name": "Bogen", "kind": "turn", "s": 2, "d": 1, "bank": 10.0},
	"steil_l": {"name": "Steilkurve", "kind": "turn", "s": 2, "d": -1, "bank": 30.0},
	"steil_r": {"name": "Steilkurve", "kind": "turn", "s": 2, "d": 1, "bank": 30.0},
	# weite Kurven (3 Felder Radius) – bei Tempo und Turbo viel leichter zu fahren (John)
	"weit_l": {"name": "Weitbogen", "kind": "turn", "s": 3, "d": -1, "bank": 8.0},
	"weit_r": {"name": "Weitbogen", "kind": "turn", "s": 3, "d": 1, "bank": 8.0},
	"steilweit_l": {"name": "Weit steil", "kind": "turn", "s": 3, "d": -1, "bank": 26.0},
	"steilweit_r": {"name": "Weit steil", "kind": "turn", "s": 3, "d": 1, "bank": 26.0},
	"hoch": {"name": "Berg hoch", "kind": "straight", "n": 2, "dl": 1},
	"runter": {"name": "Berg runter", "kind": "straight", "n": 2, "dl": -1},
	"kuppe": {"name": "Kuppe", "kind": "bump", "n": 2, "bump": 5.0},
	"schikane": {"name": "Schikane", "kind": "chicane", "n": 2, "off": 7.0},
	"eng": {"name": "Engstelle", "kind": "narrow", "n": 2, "w": 7.5},
	"tunnel": {"name": "Tunnel", "kind": "straight", "n": 2, "tunnel": true},
	"wasser": {"name": "Wasser", "kind": "straight", "n": 2, "water": true},
	"dunkeltunnel": {"name": "Dunkeltunnel", "kind": "straight", "n": 2, "tunnel": true, "dark": true},
	"flachtunnel": {"name": "Flachtunnel", "kind": "straight", "n": 2, "tunnel": true, "flat": true},
	"boost": {"name": "Boost", "kind": "straight", "n": 1, "boost": true},
}
const PALETTE := ["gerade", "lang", "kurve_l", "kurve_r", "bogen_l", "bogen_r", "steil_l", "steil_r", "weit_l", "weit_r", "steilweit_l", "steilweit_r",
	"hoch", "runter", "kuppe", "schikane", "eng", "boost", "tunnel", "flachtunnel", "dunkeltunnel", "wasser"]
const EXAMPLE := ["ziel", "lang", "steil_r", "steil_r", "hoch", "runter", "boost", "bogen_r", "bogen_r", "kuppe"]

var pieces: Array = []        # Liste der Teil-IDs, Teil 0 ist immer der Start
var geo: Array = []           # berechnete Geometrie je Teil
var bad: Dictionary = {}      # Teile, die sich mit anderen überschneiden
var closed := false
var cursor := -1              # ausgewähltes Teil (Ende der Markierung): neue Teile kommen dahinter (−1 = ans Ende)
var sel_a := -1               # Anfang der Markierung (bis „cursor“)
var mods_h: Array = []        # Höhe je Teil (Meter, zusätzlich zur Stufe)
var mods_t: Array = []        # Neigung je Teil (Grad, zusätzlich)
var mods_tun: Array = []      # Tunnel über diesem Teil (an/aus)
var tunnel_root: Node3D
const STEP_H := 3.0
const STEP_T := 5.0
var ctx_bar: Control          # Leiste für die Markierung (hoch, runter, neigen)
var ctx_lbl: Label
var hlabel: Label3D
var undo_stack: Array = []
var redo_stack: Array = []

var track: AGTrack
var cam: Camera3D
var world: Node3D
var env_node: WorldEnvironment
var hl_mesh: MeshInstance3D   # farbige Felder (Auswahl, Vorschau)
var arrow: MeshInstance3D     # grüner Pfeil: hier kommt das nächste Teil hin
var ui: CanvasLayer
var stage: Control
var status: Label
var mode3d := false
var cam_center := Vector3.ZERO
var cam_size := 400.0
var cam_yaw := 0.6
var cam_pitch := 0.69         # Blickwinkel von oben in der 3D-Ansicht
var _ang := 0.0               # Winkel zwischen zwei Fingern (Drehen)
var _mid := Vector2.ZERO      # Mitte zwischen zwei Fingern (Kippen)
var swap_mode := false       # „Tauschen“: Teile-Knopf ersetzt die markierten Teile
var swap_btns := {}
# tubeOut: Tunnel-Reiter unten – Tunnelarten werden über die Markierung gelegt (auch Kurven), die Strecke bleibt (John)
# mods_tun je Teil: 0 kein · 1 Tunnel · 2 Dunkel · 3 Flach · 4 Labor · 5 Puls · 6 Industrie · 7 Waben · 8 Raster
const TUN_KINDS := [[0, "Kein Tunnel", Color(0.3, 0.32, 0.36)], [1, "Normal", Color(0.45, 0.85, 1.0)], [3, "Flach", Color(0.5, 0.7, 1.0)],
	[2, "Dunkel", Color(1.0, 0.3, 0.8)], [4, "Labor", Color(0.95, 0.95, 0.95)], [5, "Puls", Color(0.2, 1.0, 0.9)],
	[6, "Industrie", Color(1.0, 0.75, 0.1)], [7, "Waben", Color(1.0, 0.55, 0.15)], [8, "Raster", Color(0.75, 0.3, 1.0)],
	[9, "Datenstrom", Color(0.7, 0.3, 1.0)], [10, "Hyperraum", Color(0.55, 0.7, 1.0)], [11, "Zeichen", Color(0.95, 0.95, 0.95)],
	[12, "LED 1", Color(0.2, 0.9, 1.0)], [13, "Scanner", Color(1.0, 0.25, 0.3)], [14, "Synthwave", Color(1.0, 0.35, 0.85)],
	[15, "Platine", Color(1.0, 0.75, 0.3)], [16, "Glitch", Color(0.95, 0.95, 0.95)], [17, "Hologramm", Color(0.6, 0.9, 1.0)],
	[18, "Equalizer", Color(0.3, 1.0, 0.6)], [19, "LED 2", Color(1.0, 0.45, 0.4)], [20, "LED 3", Color(0.4, 0.6, 1.0)],
	[21, "Lebendig", Color(0.3, 1.0, 0.5)], [22, "Fake-3D", Color(0.2, 0.9, 1.0)], [23, "Atmend", Color(0.6, 0.45, 1.0)],
	[24, "Herzschlag", Color(1.0, 0.25, 0.4)], [25, "Spiegel", Color(0.4, 0.9, 1.0)],
	[26, "Wächter", Color(0.3, 1.0, 0.5)], [27, "Stadion", Color(1.0, 0.8, 0.25)], [28, "Neuronen", Color(0.75, 0.45, 1.0)],
	[29, "Verfolger", Color(1.0, 0.35, 0.3)], [30, "Himmel", Color(0.6, 0.85, 1.0)], [31, "Dämon", Color(1.0, 0.2, 0.1)],
	[32, "Happy", Color(1.0, 0.6, 0.9)], [33, "Edel", Color(1.0, 0.8, 0.35)], [34, "Basalt", Color(1.0, 0.4, 0.1)], [35, "Hypnose", Color(1.0, 0.85, 0.1)],
	[36, "Spirale", Color(1.0, 0.2, 0.8)], [37, "Tiefe", Color(1.0, 0.05, 0.1)],
	[38, "Rippen", Color(0.15, 0.85, 1.0)], [39, "Laser", Color(1.0, 0.1, 0.12)], [40, "Monolith", Color(1.0, 0.55, 0.2)], [41, "Daumenkino", Color(0.3, 0.9, 1.0)], [42, "Noir", Color(1.0, 1.0, 1.0)]]
var tun_mode := false
var tun_grid: GridContainer = null
var piece_grid: Control = null
var tun_btn: Button = null
var _pick_cd := {}            # Waffensäulen: kurz weg nach dem Einsammeln
var start_piece := 0          # an welchem Teil Start und Ziel liegen (nur beim Rundkurs verschiebbar)
var _last_tap_t := -10.0
var _last_tap_p := Vector2.ZERO
var preview := {}             # Vorschau beim Ziehen: {"at": Index, "id": Teil, "ok": bool}
var drive: Node = null
var stop_mark: Node3D = null    # „Hier angehalten“-Markierung nach der Testfahrt
var stop_off := -1.0            # genaue Stelle (Strecken-Meter), an der die letzte Testfahrt endete
var stop_piece := -1
var music: AudioStreamPlayer
var _touch := {}              # aktive Finger
var _press_pos := Vector2.ZERO
var _moved := false
var _pinch := 0.0
var _t := 0.0

# Deko und Himmel (Etappe 3 und 4)
var tab := "strecke"          # "strecke", "deko", "himmel"
# tubeOut (zweite App): keine Außenwelt – kein Himmel, keine Deko, kein Wasser im Baukasten (John)
var TUBE := OS.has_feature("tubeout") or OS.get_environment("TUBEOUT") != ""
var decos: Array = []         # [{id, mode, off/lat/side oder x/z, rot, sc}]
var deco_sel := -1
var placing := ""             # Deko „in der Hand“: nächster Tipp setzt sie ab
var sky := {}
var dress: Node3D             # Boden, Stützen, Deko – bleibt bei der Testfahrt sichtbar
var deco_root: Node3D
var ground: MeshInstance3D
var pillars: MultiMeshInstance3D
var sun: DirectionalLight3D
var sel_ring: MeshInstance3D
var pal_track: Control
var pal_deco: Control
var pal_sky: Control
var deco_grid: GridContainer
var auto_btns: Array = []
var auto_den := 1.0          # Deko-Automatik: Dichte für „alles“ (Weniger/Mehr ohne gewählten Typ)
var auto_n: Dictionary = {}  # Deko-Automatik: feste Anzahl je Typ (Weniger/Mehr mit gewähltem Typ)
var deco_bar: Control
var deco_lbl: Label
var tools_bar: Control
var tab_btns := {}
var sliders := {}
var world_btns := {}


func _ready() -> void:
	get_tree().paused = false
	dress = Node3D.new()
	dress.name = "Dress"
	add_child(dress)
	_build_env()
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	_build_grid()
	deco_root = Node3D.new()
	dress.add_child(deco_root)
	pillars = MultiMeshInstance3D.new()
	dress.add_child(pillars)
	sel_ring = MeshInstance3D.new()
	sel_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(sel_ring)
	track = AGTrack.new()
	track.name = "Track"
	track.build_collision = false
	world.add_child(track)
	hl_mesh = MeshInstance3D.new()
	hl_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(hl_mesh)
	arrow = _make_arrow()
	world.add_child(arrow)
	cam = Camera3D.new()
	cam.far = 6000.0
	add_child(cam)
	cam.make_current()
	_build_ui()
	_index_load()
	_load()
	_apply_sky()
	_rebuild()
	_fit_view()
	# Rennversion fehlt (z. B. Strecken frisch aus AntiGrav übernommen): gleich neu erzeugen
	if not FileAccess.file_exists(RACE_FILE):
		_export_race()
	_set_tab("strecke")
	set_swap(false)
	_play_music()
	_export_race()   # Rennversion immer auf dem neuesten Stand halten
	if auto_race:
		auto_race = false
		_start_race.call_deferred(true)


# ================================================================== Geometrie der Teile

func _dir3(h: int) -> Vector3:
	var d: Vector2i = DIRS[posmod(h, 4)]
	return Vector3(d.x, 0, d.y)


func _cell_center(c: Vector2i, l: int) -> Vector3:
	return Vector3(c.x * C, l * H, c.y * C)


## Berechnet ein Teil ab einer Andockstelle: belegte Felder, nächste Andockstelle, Kurvenpunkte
func _piece_geo(id: String, cur: Dictionary) -> Dictionary:
	var p: Dictionary = PIECES[id]
	var c: Vector2i = cur.c
	var h: int = cur.h
	var l: int = cur.l
	var d := _dir3(h)
	var d2: Vector2i = DIRS[posmod(h, 4)]
	var E := _cell_center(c, l) - d * C * 0.5
	var segs: Array = []
	var cells: Array = []
	var nxt := {}
	var objs: Array = []
	match str(p.kind):
		"straight":
			var n: int = p.n
			var dl: int = p.get("dl", 0)
			segs.append({"pos": E + d * n * C + Vector3.UP * dl * H, "tan": d, "h": n * C / 3.0, "tilt": 0.0, "w": W})
			for k in n:
				cells.append([c + d2 * k, mini(l, l + dl), maxi(l, l + dl)])
			nxt = {"c": c + d2 * n, "h": h, "l": l + dl}
			if p.get("boost", false):
				objs.append({"kind": "boost", "pos": E + d * C * 0.5})
		"bump":
			segs.append({"pos": E + d * C + Vector3.UP * float(p.bump), "tan": d, "h": C / 3.0, "tilt": 0.0, "w": W})
			segs.append({"pos": E + d * 2.0 * C, "tan": d, "h": C / 3.0, "tilt": 0.0, "w": W})
			cells = [[c, l, l + 1], [c + d2, l, l + 1]]
			nxt = {"c": c + d2 * 2, "h": h, "l": l}
		"chicane":
			var rv := _dir3(h + 1)
			segs.append({"pos": E + d * C + rv * float(p.off), "tan": d, "h": C / 3.0, "tilt": 0.0, "w": W})
			segs.append({"pos": E + d * 2.0 * C, "tan": d, "h": C / 3.0, "tilt": 0.0, "w": W})
			cells = [[c, l, l], [c + d2, l, l]]
			nxt = {"c": c + d2 * 2, "h": h, "l": l}
		"narrow":
			# Fahrbahn wird auf gut der Hälfte schmal, dann wieder breit
			segs.append({"pos": E + d * C * 0.55, "tan": d, "h": C * 0.18, "tilt": 0.0, "w": float(p.w)})
			segs.append({"pos": E + d * C * 1.45, "tan": d, "h": C * 0.3, "tilt": 0.0, "w": float(p.w)})
			segs.append({"pos": E + d * C * 2.0, "tan": d, "h": C * 0.18, "tilt": 0.0, "w": W})
			cells = [[c, l, l], [c + d2, l, l]]
			nxt = {"c": c + d2 * 2, "h": h, "l": l}
		"turn":
			var s: int = p.s
			var sd: int = p.d
			var rv := _dir3(h + sd)
			var r2: Vector2i = DIRS[posmod(h + sd, 4)]
			var r := (s - 0.5) * C
			var ctr := E + rv * r
			var k := r * 0.2652   # Bézier-Anfasser für 45°-Bögen
			for th in [PI * 0.25, PI * 0.5]:
				var pos := ctr - rv * r * cos(th) + d * r * sin(th)
				var tan := (d * cos(th) + rv * sin(th)).normalized()
				var tilt := deg_to_rad(float(p.bank) * sd) if th < 1.0 else 0.0
				segs.append({"pos": pos, "tan": tan, "h": k, "tilt": tilt, "w": W})
			if s == 1:
				cells = [[c, l, l]]
				nxt = {"c": c + r2, "h": posmod(h + sd, 4), "l": l}
			else:
				# s×s Felder: einfahren in c, ausfahren s−1 Felder voraus und s Felder zur Seite
				cells = []
				for ii in s:
					for jj in s:
						cells.append([c + d2 * ii + r2 * jj, l, l])
				nxt = {"c": c + d2 * (s - 1) + r2 * s, "h": posmod(h + sd, 4), "l": l}
	return {"id": id, "start": cur, "E": E, "tan0": d, "segs": segs, "cells": cells, "next": nxt, "objs": objs}


func _chain(list: Array, mh: Array = [], mt: Array = []) -> Dictionary:
	var cur := {"c": Vector2i.ZERO, "h": 0, "l": 0}
	var out: Array = []
	for i in list.size():
		var g := _piece_geo(list[i], cur)
		out.append(g)
		cur = g.next
	var n := list.size()
	var cl: bool = n > 1 and cur.c == Vector2i.ZERO and cur.h == 0 and cur.l == 0
	# Zwei Kurven in dieselbe Richtung hintereinander: die Neigung bleibt an der Nahtstelle erhalten.
	# Sonst ginge sie dort kurz auf null zurück – das gab den „Hubbel“ zwischen zwei Steilkurven.
	for i in n:
		var j := i + 1
		if j >= n:
			if not cl:
				continue
			j = 0
		var pa: Dictionary = PIECES[list[i]]
		var pb: Dictionary = PIECES[list[j]]
		if str(pa.kind) == "turn" and str(pb.kind) == "turn" and int(pa.d) == int(pb.d):
			var bank := minf(float(pa.bank), float(pb.bank)) * int(pa.d)
			var gs: Array = out[i].segs
			gs[gs.size() - 1].tilt = deg_to_rad(bank)
			if j == 0:
				out[0].tilt_base = deg_to_rad(bank)
	# Höhe und Neigung je Teil: an den Nahtstellen gewinnt das „stärkere“ Nachbarteil – so werden die Teile
	# vor und hinter einer angehobenen Strecke zu sanften Auffahrten, die Markierung selbst bleibt eben
	var mH := func(k: int) -> float: return float(mh[k]) if k >= 0 and k < mh.size() else 0.0
	var mT := func(k: int) -> float: return float(mt[k]) if k >= 0 and k < mt.size() else 0.0
	var pick := func(a: float, b: float) -> float: return a if absf(a) >= absf(b) else b
	var JH: Array = []
	var JT: Array = []
	for k in n + 1:
		var a := k - 1
		var b := k
		if k == 0:
			a = n - 1 if cl else 0
		if k == n:
			b = 0 if cl else n - 1
		JH.append(pick.call(mH.call(a), mH.call(b)))
		JT.append(pick.call(mT.call(a), mT.call(b)))
	for i in n:
		var g: Dictionary = out[i]
		var ns: int = g.segs.size()
		g.E = (g.E as Vector3) + Vector3.UP * float(JH[i])
		g.tilt0 = deg_to_rad(float(JT[i])) + float(g.get("tilt_base", 0.0))
		for k in ns:
			var f := float(k + 1) / ns
			var sg: Dictionary = g.segs[k]
			sg.pos = (sg.pos as Vector3) + Vector3.UP * lerpf(JH[i], JH[i + 1], f)
			sg.tilt = float(sg.tilt) + deg_to_rad(lerpf(JT[i], JT[i + 1], f) if k < ns - 1 else float(JT[i + 1]))
		for o in g.objs:
			o.pos = (o.pos as Vector3) + Vector3.UP * lerpf(JH[i], JH[i + 1], 0.5)
		# Höhenbereich des Teils (für Brücken)
		var y0 := (g.E as Vector3).y
		var y1 := y0
		for sg in g.segs:
			y0 = minf(y0, (sg.pos as Vector3).y)
			y1 = maxf(y1, (sg.pos as Vector3).y)
		g.y0 = y0
		g.y1 = y1
	var occ := {}
	var badset := {}
	for i in n:
		var g: Dictionary = out[i]
		for ce in g.cells:
			var key := "%d,%d" % [ce[0].x, ce[0].y]
			if occ.has(key):
				for o in occ[key]:
					# Brücke erlaubt, wenn mindestens 10 m Höhe dazwischen liegen
					if not (float(g.y0) - float(o[1]) >= 10.0 or float(o[0]) - float(g.y1) >= 10.0):
						badset[i] = true
						badset[o[2]] = true
			else:
				occ[key] = []
			occ[key].append([g.y0, g.y1, i])
	return {"geo": out, "bad": badset, "closed": cl, "end": cur}


# Kurvenpunkte zusammensetzen: jeder Punkt bekommt Anfasser in Fahrtrichtung, so werden Übergänge weich
func _make_data() -> AGTrackData:
	var pts: Array = []
	var g0: Dictionary = geo[0]
	pts.append({"pos": g0.E, "tan": g0.tan0, "tilt": float(g0.get("tilt0", 0.0)), "w": W, "hin": 0.0, "hout": 0.0})
	var first_pt := {}
	for gi in geo.size():
		var g: Dictionary = geo[gi]
		first_pt[gi] = pts.size() - 1
		for s in g.segs:
			pts[pts.size() - 1].hout = s.h
			pts.append({"pos": s.pos, "tan": s.tan, "tilt": s.tilt, "w": s.w, "hin": s.h, "hout": 0.0})
	if closed:
		var last: Dictionary = pts.pop_back()
		pts[0].hin = last.hin
		# Start/Ziel verschoben: Kurve beginnt am gewählten Teil (dort liegt dann das Schachbrett)
		if start_piece > 0 and first_pt.has(start_piece):
			var k: int = first_pt[start_piece]
			pts = pts.slice(k) + pts.slice(0, k)
	# Neigung weich übergeben: höchstens 1,5° pro Meter Unterschied zwischen Nachbarpunkten – z. B. Gerade nach links
	# geneigt, danach Steilkurve nach rechts: dann dreht die Fahrbahn sanft um statt mit einem Ruck (wird nur beim
	# Bauen gerechnet, kostet im Rennen nichts)
	var nP := pts.size()
	if nP > 2:
		var rate := deg_to_rad(1.5)
		var dist := PackedFloat32Array()
		for i in nP:
			var j := (i + 1) % nP
			dist.append(((pts[i].pos as Vector3) - (pts[j].pos as Vector3)).length())
		for _pass in 2:
			for i in range(1, nP if closed else nP):
				var a := i - 1
				var lim := rate * dist[a]
				pts[i].tilt = clampf(float(pts[i].tilt), float(pts[a].tilt) - lim, float(pts[a].tilt) + lim)
			if closed:
				pts[0].tilt = clampf(float(pts[0].tilt), float(pts[nP - 1].tilt) - rate * dist[nP - 1], float(pts[nP - 1].tilt) + rate * dist[nP - 1])
			for i in range(nP - 2, -1, -1):
				var b := i + 1
				var lim2 := rate * dist[i]
				pts[i].tilt = clampf(float(pts[i].tilt), float(pts[b].tilt) - lim2, float(pts[b].tilt) + lim2)
	var c := Curve3D.new()
	c.bake_interval = 0.5
	var ws := PackedFloat32Array()
	for p in pts:
		var t: Vector3 = p.tan
		c.add_point(p.pos, -t * float(p.hin), t * float(p.hout))
		c.set_point_tilt(c.point_count - 1, p.tilt)
		ws.append(float(p.w) * _wf())
	var d := AGTrackData.new()
	d.track_name = "Baukasten-Strecke"
	d.default_width = W * _wf()
	d.closed = closed
	d.curve = c
	d.widths = ws   # erst nach Kurve und „closed“ setzen – sonst gleicht die Kurve die Breiten weg (Engstelle war sonst so breit wie eine Gerade)
	d.mesh_step = 2.0
	d.texture_length = 16.0
	var objs: Array[AGTrackObject] = []
	for g in geo:
		for o in g.objs:
			if o.kind == "boost":
				var ob := AGTrackObject.make(AGTrackObject.Kind.BOOST, c.get_closest_offset(o.pos), 0.0)
				ob.length = 14.0
				ob.width = 6.0
				objs.append(ob)
	# Boost-Felder aus der Deko: gezielt links/rechts/mittig, wie im Spiel
	for e in decos:
		if str(e.get("id", "")) == "boostpad":
			var bp := AGTrackObject.make(AGTrackObject.Kind.BOOST, float(e.get("off", 0.0)), float(e.get("lat", 0.0)) / 0.8 * 0.9)
			bp.length = 11.0
			bp.width = 4.5
			objs.append(bp)
	d.objects = objs
	return d


# ================================================================== Bearbeiten

func _snapshot() -> Array:
	return [pieces.duplicate(), cursor, sel_a, mods_h.duplicate(), mods_t.duplicate(), decos.duplicate(true), sky.duplicate(), start_piece, mods_tun.duplicate()]


func _push_undo() -> void:
	stop_off = -1.0   # Strecke ändert sich: die gemerkte Haltestelle passt nicht mehr genau
	_clear_stop_mark()
	undo_stack.append(_snapshot())
	if undo_stack.size() > 100:
		undo_stack.pop_front()
	redo_stack.clear()   # neue Änderung: „Vor“ gilt nur direkt nach „Zurück“


func _undo() -> void:
	if undo_stack.is_empty():
		_say("Nichts mehr rückgängig zu machen")
		return
	redo_stack.append(_snapshot())
	_restore(undo_stack.pop_back())


# „Vor“ (John): nimmt ein „Zurück“ wieder zurück
func _redo() -> void:
	if redo_stack.is_empty():
		_say("Nichts zum Wiederholen")
		return
	undo_stack.append(_snapshot())
	_restore(redo_stack.pop_back())


func _restore(u: Array) -> void:
	stop_off = -1.0
	_clear_stop_mark()
	pieces = u[0]
	cursor = u[1]
	sel_a = u[2]
	mods_h = u[3]
	mods_t = u[4]
	mods_tun = u[8]
	decos = u[5]
	start_piece = u[7]
	if (u[6] as Dictionary).get("world", "") != sky.get("world", ""):
		sky = u[6]
		_apply_sky()
		_fill_deco_palette()
	else:
		sky = u[6]
		_apply_sky()
	deco_sel = -1
	_sync_sliders()
	_rebuild()
	_save()


func _insert_at() -> int:
	return pieces.size() if cursor < 0 else cursor + 1


func add_piece(id: String, at: int = -1) -> void:
	if swap_mode and at < 0:
		replace_sel(id)
		return
	if at < 0:
		at = _insert_at()
	at = clampi(at, 1, pieces.size())
	_push_undo()
	pieces.insert(at, id)
	# neues Teil übernimmt Höhe und Neigung des Vorgängers (eine Brücke läuft weiter)
	_sync_mods()
	mods_h.insert(at, mods_h[at - 1] if at - 1 < mods_h.size() else 0.0)
	mods_t.insert(at, 0.0)
	mods_tun.insert(at, mods_tun[at - 1] if at - 1 < mods_tun.size() and at < pieces.size() - 1 else 0)
	if start_piece > 0 and at <= start_piece:
		start_piece += 1
	cursor = at if at < pieces.size() - 1 else -1
	sel_a = cursor
	_rebuild()
	_fit_view()   # beim Bauen immer alles im Blick (John)
	_save()
	_sfx_click()
	if bad.has(at):
		_say("Das Teil stößt an die Strecke – rot markiert. Rückgängig oder anderes Teil wählen.")
	elif closed:
		_say("Rundkurs geschlossen – bereit für die Testfahrt!")


# markierte Teile durch ein anderes Teil ersetzen (z. B. Bogen → Steilkurve, Gerade → Boost)
func replace_sel(id: String) -> void:
	if cursor < 0:
		_say("Zum Tauschen erst ein Teil antippen")
		return
	if sel_a <= 0 and cursor == 0:
		_say("Der Start bleibt – tausche ein anderes Teil")
		return
	# gerade Teile verschiedener Länge (Gerade 1, Lang/Tunnel/Flachtunnel/Wasser 2): Gesamtlänge bleibt gleich,
	# sonst ginge der Rundkurs auf (John) – z. B. zwei Geraden → ein Flachtunnel, ein Lang → zwei Geraden
	var idx: Array = _sel_indices().filter(func(k): return k >= 1)
	var nn := _plain_n(id)
	if nn > 0 and not idx.is_empty() and sel_a >= 1 and sel_a <= cursor:
		var S := 0
		var plain := true
		for k in idx:
			var m := _plain_n(pieces[k])
			if m <= 0:
				plain = false
				break
			S += m
		# zu kurz markiert (z. B. eine Gerade für den 2 Felder langen Flachtunnel): die folgenden geraden Teile
		# automatisch mitnehmen, bis die Länge aufgeht (John)
		if plain and S % nn != 0:
			var c2 := cursor
			var S2 := S
			while S2 % nn != 0 and c2 + 1 < pieces.size() and _plain_n(pieces[c2 + 1]) > 0:
				c2 += 1
				S2 += _plain_n(pieces[c2])
			if S2 % nn == 0:
				cursor = c2
				S = S2
				idx = _sel_indices().filter(func(k): return k >= 1)
		if plain and S != nn * idx.size():
			if S % nn != 0:
				_say("%s ist %d Felder lang – dahinter liegt kein passendes gerades Stück. Markier gerade Teile mit zusammen %d Feldern, dann bleibt die Runde zu" % [PIECES[id].name, nn, nn])
				return
			_push_undo()
			_sync_mods()
			var cnt := S / nn
			var h0: float = mods_h[sel_a]
			var t0: float = mods_t[sel_a]
			for _r in idx.size():
				pieces.remove_at(sel_a)
				mods_h.remove_at(sel_a)
				mods_t.remove_at(sel_a)
				mods_tun.remove_at(sel_a)
			for _r in cnt:
				pieces.insert(sel_a, id)
				mods_h.insert(sel_a, h0)
				mods_t.insert(sel_a, t0)
				mods_tun.insert(sel_a, false)
			cursor = sel_a + cnt - 1
			_rebuild()
			_fit_view()
			_save()
			_sfx_click()
			_say("Getauscht: %s (Länge bleibt gleich)" % PIECES[id].name)
			return
	_push_undo()
	for k in _sel_indices():
		if k >= 1:
			pieces[k] = id
	_rebuild()
	_save()
	_sfx_click()
	if not bad.is_empty():
		_say("Getauscht – passt aber nicht ganz (rot). Rückgängig oder anderes Teil.")
	else:
		_say("Getauscht: %s" % PIECES[id].name)


# Länge eines „schlichten“ geraden Teils (ohne Höhenänderung, Kuppe usw.), sonst 0
func _plain_n(pid: String) -> int:
	var p: Dictionary = PIECES[pid]
	if str(p.kind) != "straight" or p.has("dl") or pid == "ziel":
		return 0
	return int(p.get("n", 1))


# Knopf in einer Wisch-Reihe: seitlich wischen schiebt die Reihe (auch direkt auf dem Knopf), Tippen löst aus
func _swipe_hook(b: Control, sc: ScrollContainer) -> void:
	b.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				b.set_meta("swiped", false)
				b.set_meta("dx", 0.0)
				fling_stop(sc)
			elif b.get_meta("swiped", false):
				fling_release(sc)
		elif e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			var dx: float = float(b.get_meta("dx", 0.0)) + e.relative.x
			b.set_meta("dx", dx)
			if b.get_meta("swiped", false) or absf(dx) > 12.0:
				b.set_meta("swiped", true)
				fling_move(sc, e.relative.x))


# Schwung beim Wischen (John: anstupsen und die Reihe rollt weiter – auch wenn der Finger auf einer Kachel startet):
# beim Wischen wird das Tempo mitgemessen, beim Loslassen gleitet die Reihe weiter und bremst sanft ab
func fling_stop(sc: ScrollContainer) -> void:
	var tw = sc.get_meta("ftw") if sc.has_meta("ftw") else null
	if tw is Tween and (tw as Tween).is_valid():
		(tw as Tween).kill()
	sc.set_meta("fv", 0.0)
	sc.set_meta("ft", Time.get_ticks_usec())


func fling_move(sc: ScrollContainer, rel: float) -> void:
	sc.scroll_horizontal -= int(rel)
	var now := Time.get_ticks_usec()
	var dt := maxf(0.004, float(now - int(sc.get_meta("ft", now))) / 1000000.0)
	sc.set_meta("ft", now)
	var v := -rel / dt
	sc.set_meta("fv", lerpf(float(sc.get_meta("fv", 0.0)), v, 0.45))


func fling_release(sc: ScrollContainer) -> void:
	var v := float(sc.get_meta("fv", 0.0))
	# Finger lag vorm Loslassen still → kein Schwung
	if float(Time.get_ticks_usec() - int(sc.get_meta("ft", 0))) / 1000000.0 > 0.08 or absf(v) < 150.0:
		return
	v = clampf(v, -6000.0, 6000.0)
	var dur := clampf(absf(v) / 2500.0, 0.35, 1.3)
	var target := clampi(sc.scroll_horizontal + int(v * dur * 0.4), 0, 1000000)
	var tw := sc.create_tween()
	tw.tween_property(sc, "scroll_horizontal", target, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	sc.set_meta("ftw", tw)


# Tunnel-Favoriten (John: die guten markieren, später die anderen löschen): Kachel lange drücken = ★ an/aus,
# Favoriten stehen vorne in der Reihe. Gespeichert in user://builder/tun_fav.json
const TUN_FAV_FILE := "user://builder/tun_fav.json"
var tun_fav := {}
func _load_tun_fav() -> void:
	if FileAccess.file_exists(TUN_FAV_FILE):
		var j = JSON.parse_string(FileAccess.get_file_as_string(TUN_FAV_FILE))
		if j is Dictionary:
			tun_fav = j


func _toggle_tun_fav(kind: int) -> void:
	var key := str(kind)
	if tun_fav.has(key):
		tun_fav.erase(key)
	else:
		tun_fav[key] = true
	var f := FileAccess.open(TUN_FAV_FILE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(tun_fav))
		f.close()
	_fill_tun_grid()
	for t in TUN_KINDS:
		if int(t[0]) == kind:
			_say(("★ %s ist Favorit" if tun_fav.has(key) else "%s kein Favorit mehr") % t[1])


func _fill_tun_grid() -> void:
	if tun_grid == null:
		return
	if tun_fav.is_empty():
		_load_tun_fav()
	for c in tun_grid.get_children():
		c.queue_free()
	var tsc: ScrollContainer = tun_grid.get_parent()
	var lst: Array = TUN_KINDS.duplicate()
	# „Kein Tunnel“ bleibt vorn, dann die Favoriten, dann der Rest
	var fav: Array = lst.filter(func(t): return int(t[0]) != 0 and tun_fav.has(str(t[0])))
	var rest: Array = lst.filter(func(t): return int(t[0]) != 0 and not tun_fav.has(str(t[0])))
	lst = [TUN_KINDS[0]] + fav + rest
	for t in lst:
		var isf: bool = tun_fav.has(str(t[0]))
		var tb := _btn(("★ " if isf else "") + str(t[1]))
		tb.add_theme_font_size_override("font_size", 22)
		tb.custom_minimum_size.y = 58
		tb.custom_minimum_size.x = 150
		tb.add_theme_color_override("font_color", t[2])
		if isf:
			var st := _style(Color(0.25, 0.18, 0.02, 0.9), Color(1.0, 0.8, 0.2))
			for k in ["normal", "hover", "focus"]:
				tb.add_theme_stylebox_override(k, st)
		var kd: int = t[0]
		_swipe_hook(tb, tsc)
		tb.button_down.connect(func() -> void:
			tb.set_meta("held", false)
			if kd == 0:
				return
			var tm := get_tree().create_timer(0.6)
			tm.timeout.connect(func() -> void:
				if is_instance_valid(tb) and tb.button_pressed and not tb.get_meta("swiped", false):
					tb.set_meta("held", true)
					_toggle_tun_fav(kd)))
		tb.pressed.connect(func() -> void:
			if not tb.get_meta("swiped", false) and not tb.get_meta("held", false):
				apply_tunnel(kd))
		tun_grid.add_child(tb)


func set_tun_mode(on: bool) -> void:
	tun_mode = on
	if piece_grid != null:
		piece_grid.visible = not on
	if tun_grid != null:
		tun_grid.get_parent().visible = on
	if tun_btn != null:
		var st := _style(Color(0.93, 0.41, 0.18) if on else Color(0.05, 0.06, 0.1, 0.82), Color(1, 0.7, 0.54) if on else Color(1, 1, 1, 0.25))
		for k in ["normal", "hover", "focus"]:
			tun_btn.add_theme_stylebox_override(k, st)
	if on:
		for k in swap_btns:
			var st2 := _style(Color(0.05, 0.06, 0.1, 0.82), Color(1, 1, 1, 0.25))
			for kk in ["normal", "hover", "focus"]:
				(swap_btns[k] as Button).add_theme_stylebox_override(kk, st2)
		_say("Tunnel: Teile markieren, Tunnelart antippen · lange drücken = ★ Favorit")


func apply_tunnel(kind: int) -> void:
	if cursor < 0:
		_say("Erst ein Teil antippen (oder mehrere markieren)")
		return
	_push_undo()
	_sync_mods()
	for k in _sel_indices():
		mods_tun[k] = kind
	_rebuild()
	_save()
	for t in TUN_KINDS:
		if int(t[0]) == kind:
			_say(("Tunnel weg" if kind == 0 else "%s-Tunnel drübergelegt" % t[1]))


func set_swap(on: bool) -> void:
	if tun_mode:
		set_tun_mode(false)
	swap_mode = on
	for k in swap_btns:
		var b: Button = swap_btns[k]
		var act: bool = (k == "swap") == on
		var st := _style(Color(0.93, 0.41, 0.18) if act else Color(0.05, 0.06, 0.1, 0.82), Color(1, 0.7, 0.54) if act else Color(1, 1, 1, 0.25))
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st)
		b.add_theme_stylebox_override("focus", st)
	if on:
		_say("Tauschen: Teil antippen, dann unten das neue Teil wählen")


func delete_piece() -> void:
	var i := cursor if cursor >= 0 else pieces.size() - 1
	if i <= 0:
		_say("Der Start bleibt immer drin")
		return
	_push_undo()
	_sync_mods()
	if sel_a > cursor:
		_say("Über den Start hinweg löschen geht nicht – lösch die Teile vor und hinter dem Start einzeln")
		return
	if sel_a >= 1 and cursor >= sel_a and cursor - sel_a > 0:
		# ganze Markierung löschen
		for k in range(cursor, sel_a - 1, -1):
			pieces.remove_at(k)
			mods_h.remove_at(k)
			mods_t.remove_at(k)
			mods_tun.remove_at(k)
		i = sel_a
	else:
		pieces.remove_at(i)
		mods_h.remove_at(i)
		mods_t.remove_at(i)
		mods_tun.remove_at(i)
	if start_piece >= pieces.size() or (start_piece > 0 and start_piece >= i):
		start_piece = 0
	cursor = i - 1 if i - 1 > 0 and i - 1 < pieces.size() else -1
	sel_a = cursor
	_rebuild()
	_fit_view()
	_save()
	_sfx_click()


func new_track() -> void:
	_push_undo()
	pieces = ["ziel"]
	start_piece = 0
	mods_h = [0.0]
	mods_t = [0.0]
	mods_tun = [false]
	cursor = -1
	sel_a = -1
	_rebuild()
	_save()
	_fit_view()
	_say("Neue Strecke – tippe unten auf Teile oder zieh sie an den grünen Pfeil")


func _sync_mods() -> void:
	while mods_h.size() < pieces.size():
		mods_h.append(0.0)
	while mods_t.size() < pieces.size():
		mods_t.append(0.0)
	while mods_tun.size() < pieces.size():
		mods_tun.append(false)
	mods_h.resize(pieces.size())
	mods_t.resize(pieces.size())
	mods_tun.resize(pieces.size())


# Flachtunnel: breit und niedrig mit Neonleisten quer unter der Decke (John)
# Tunnelstil: 0 = normal, 1 = flach, 2 = dunkel (schwarz mit Neon-Graffiti, John)
func _tstyle(i: int) -> int:
	var p: Dictionary = PIECES[pieces[i]]
	if p.get("flat", false):
		return 1
	if p.get("dark", false):
		return 2
	if i < mods_tun.size() and mods_tun[i] != null:
		var mt := int(mods_tun[i])
		if mt == 2:
			return 2
		if mt == 3:
			return 1   # Flachtunnel über beliebigem Teil
		if mt >= 4:
			return mt - 1   # 3 Labor · 4 Puls · 5 Industrie · 6 Waben · 7 Raster
	return 0


func _tun_name(i: int) -> String:
	if not _is_tunnel(i):
		return "kein Tunnel"
	var st := _tstyle(i)
	return ["Tunnel", "Flachtunnel", "Dunkeltunnel", "Labortunnel", "Pulstunnel", "Industrietunnel", "Wabentunnel", "Rastertunnel",
		"Datenstrom", "Hyperraum", "Zeichentunnel", "LED 1", "Scanner", "Synthwave", "Platine", "Glitch", "Hologramm", "Equalizer", "LED 2", "LED 3", "Lebendig", "Fake-3D", "Atmend", "Herzschlag", "Spiegel", "Wächter", "Stadion", "Neuronen", "Verfolger", "Himmel", "Dämon", "Happy", "Edel", "Basalt", "Hypnose", "Spirale", "Tiefe", "Rippen", "Laser", "Monolith", "Daumenkino", "Noir"][clampi(st, 0, 41)]


func _is_flat(i: int) -> bool:
	return bool(PIECES[pieces[i]].get("flat", false)) or (i < mods_tun.size() and mods_tun[i] != null and int(mods_tun[i]) == 3)


func _is_tunnel(i: int) -> bool:
	return bool(PIECES[pieces[i]].get("tunnel", false)) or (i < mods_tun.size() and mods_tun[i] != null and int(mods_tun[i]) > 0)


# Tunnel über die Markierung legen oder wegnehmen
func toggle_tunnel() -> void:
	if TUBE:
		set_tun_mode(not tun_mode)   # tubeOut: ∩ öffnet unten die Tunnelarten
		return
	if cursor < 0:
		_say("Erst ein Teil antippen")
		return
	_push_undo()
	_sync_mods()
	# jeder Tipp schaltet weiter: kein Tunnel → Tunnel → Dunkeltunnel (nur tubeOut) → kein Tunnel – geht auf allen Teilen,
	# auch Kurven und Start (John)
	var cur := 0
	for k in _sel_indices():
		cur = maxi(cur, int(mods_tun[k]) if mods_tun[k] != null else 0)
	var nx := (cur + 1) % (3 if TUBE else 2)
	for k in _sel_indices():
		mods_tun[k] = nx
	_rebuild()
	_save()
	_say(["Tunnel weg", "Tunnel drüber", "Dunkeltunnel drüber"][nx])


# Markierten Bereich anheben/absenken (dh in Metern) oder neigen (dt in Grad)
func shift_sel(dh: float, dt: float) -> void:
	if cursor < 0:
		_say("Erst ein Teil antippen, dann anheben oder neigen")
		return
	_push_undo()
	_sync_mods()
	var turn_deg := -1.0
	for k in _sel_indices():
		mods_h[k] = clampf(snappedf(float(mods_h[k]) + dh, 0.5), -MAX_H, MAX_H)
		var pc: Dictionary = PIECES[pieces[k]]
		if str(pc.kind) == "turn" and dt != 0.0:
			# Kurven neigen sich immer nach innen: ⟳ = steiler, ⟲ = flacher (0° … 75°)
			var b0 := float(pc.bank)
			var dd := int(pc.d)
			var m := clampf(float(mods_t[k]) * dd + (absf(dt) if dt > 0.0 else -absf(dt)), -b0, MAX_BANK - b0)
			mods_t[k] = m * dd
			turn_deg = b0 + m
		else:
			mods_t[k] = clampf(float(mods_t[k]) + dt, -45.0, 45.0)
	_rebuild()
	_save()
	if turn_deg >= 0.0:
		_say("Kurve neigt sich %d° nach innen · ⟳ steiler · ⟲ flacher" % int(round(turn_deg)))
	if bad.is_empty() and dh != 0.0 and absf(float(mods_h[sel_a])) >= 10.0:
		_say("Hoch genug für eine Brücke")


func reset_sel() -> void:
	if cursor < 0:
		return
	_push_undo()
	_sync_mods()
	for k in _sel_indices():
		mods_h[k] = 0.0
		mods_t[k] = 0.0
	_rebuild()
	_save()


# Start/Ziel an das markierte Teil legen (nur Rundkurs). Deko an der Strecke bleibt, wo sie war;
# ein Zielbogen am alten Start wandert mit.
func set_finish() -> void:
	if cursor < 0:
		_say("Erst ein Teil antippen")
		return
	if not closed:
		_say("Start und Ziel lassen sich nur beim geschlossenen Rundkurs verschieben")
		return
	_push_undo()
	var L0 := track.get_length()
	var keep: Array = []
	for e in decos:
		var near_start: bool = str(e.get("mode", "")) == "track" and (float(e.off) < 25.0 or float(e.off) > L0 - 25.0)
		keep.append([DecoLib.resolve(track, e).origin, near_start and e.id == "zielbogen"])
	start_piece = sel_a
	_rebuild()
	for k in decos.size():
		var e: Dictionary = decos[k]
		if str(e.get("mode", "")) == "track":
			e.off = 6.0 if keep[k][1] else track.closest_offset(keep[k][0])
	_rebuild_decos()
	_save()
	_say("Start und Ziel liegen jetzt hier (Schachbrett)")


func grow_sel(back: bool) -> void:
	var n := pieces.size()
	if cursor < 0:
		cursor = n - 1
		sel_a = cursor
	elif _sel_indices().size() >= n:
		pass   # schon alles markiert
	elif back:
		# beim Rundkurs über den Start hinweg nach hinten (letzte Teile vor dem Start)
		sel_a = (n - 1 if closed else 0) if sel_a == 0 else sel_a - 1
	else:
		cursor = (0 if closed else n - 1) if cursor == n - 1 else cursor + 1
	_update_highlights()


# markierte Teile in Fahrtrichtung; beim Rundkurs darf die Markierung über den Start reichen (z. B. 8, 9, 0, 1)
func _sel_indices() -> Array:
	if cursor < 0 or sel_a < 0:
		return []
	if sel_a <= cursor:
		return range(sel_a, cursor + 1)
	return range(sel_a, pieces.size()) + range(0, cursor + 1)


func _rebuild() -> void:
	if pieces.is_empty() or pieces[0] != "ziel":
		pieces.insert(0, "ziel")
	_sync_mods()
	var ch := _chain(pieces, mods_h, mods_t)
	geo = ch.geo
	bad = ch.bad
	closed = ch.closed
	if cursor >= pieces.size():
		cursor = -1
	if cursor < 0 or sel_a < 0 or sel_a >= pieces.size() or (sel_a > cursor and not closed):
		sel_a = cursor
	var d := _make_data()
	track.data = d
	_update_highlights()
	_update_status()
	_rebuild_dress()
	_tube_marks()


# tubeOut (John: „ich sehe unter dem Tunnel gar nicht, wo Beschleunigungsstreifen sind“): Boost-Felder (cyan) und
# Waffensäulen (magenta) als Leuchtmarken, die durch Tunneldecken hindurch zu sehen sind – nur im Baukasten
var tube_marks: Node3D = null
func _tube_marks() -> void:
	if not TUBE or track == null or track.data == null:
		return
	if tube_marks != null and is_instance_valid(tube_marks):
		tube_marks.queue_free()
	tube_marks = Node3D.new()
	tube_marks.name = "TubeMarks"
	track.add_child(tube_marks)
	if track.get_length() <= 0.0:
		return
	var mk := func(col: Color) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.no_depth_test = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = col
		m.render_priority = 10
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		return m
	var mb: StandardMaterial3D = mk.call(Color(0.2, 0.95, 1.0, 0.85))
	var mw: StandardMaterial3D = mk.call(Color(1.0, 0.3, 0.9, 0.75))
	var put := func(off: float, lat: float, mesh: Mesh, mat: Material, y: float) -> void:
		var fr: Transform3D = track.frame_at(off)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.transform = Transform3D(fr.basis, fr.origin + fr.basis.x * (lat * track.width_at(off) * 0.5) + fr.basis.y * y)
		tube_marks.add_child(mi)
	for o in track.data.objects:
		if o.kind == AGTrackObject.Kind.BOOST:
			var bm := BoxMesh.new()
			bm.size = Vector3(maxf(o.width, 6.0), 0.1, maxf(o.length, 14.0))
			put.call(o.offset, o.lateral, bm, mb, 0.15)
	for e in decos:
		if str(e.get("id", "")) == "waffe":
			var wm := BoxMesh.new()
			wm.size = Vector3(4.0, 8.0, 4.0)
			put.call(float(e.get("off", 0.0)), float(e.get("lat", 0.0)) / 0.8 * 0.9, wm, mw, 4.0)


# Andockstelle nach Teil i (−1 = Ende)
func _socket(i: int) -> Dictionary:
	if i < 0 or i >= geo.size():
		return geo[geo.size() - 1].next
	return geo[i].next


func _socket_pos(cur: Dictionary) -> Vector3:
	return _cell_center(cur.c, cur.l) - _dir3(cur.h) * C * 0.5


# ================================================================== Anzeige

func _update_status() -> void:
	var L := track.get_length() if track else 0.0
	var km := ("%.1f km" % (L / 1000.0)).replace(".", ",")
	var n := pieces.size()
	if not bad.is_empty():
		status.text = _cur_name() + " · " + "Teile überschneiden sich (rot) · %s · %d Teile" % [km, n]
		status.modulate = Color(1.0, 0.55, 0.45)
		_update_gap_mark()
	elif closed:
		status.text = _cur_name() + " · " + "Rundkurs geschlossen ✓ · %s · %d Teile" % [km, n]
		status.modulate = Color(0.6, 1.0, 0.65)
		_update_gap_mark()
	else:
		var e: Dictionary = geo[geo.size() - 1].next
		var dist: int = absi(e.c.x) + absi(e.c.y)
		var why := ""
		if dist == 0 and int(e.h) == 0 and int(e.l) != 0:
			# sieht von oben geschlossen aus, liegt aber eine Etage zu hoch/tief
			why = "Ende liegt %d Stufe%s zu %s → Werkzeuge: Höhe ausgleichen" % [absi(int(e.l)), "" if absi(int(e.l)) == 1 else "n", "hoch" if int(e.l) > 0 else "tief"]
		elif dist == 0 and int(e.h) != 0:
			why = "Ende ist am Start, zeigt aber in die falsche Richtung"
		elif dist <= 1 and int(e.l) != 0:
			why = "Ende %d Feld vom Start und %d Stufe%s zu %s" % [dist, absi(int(e.l)), "" if absi(int(e.l)) == 1 else "n", "hoch" if int(e.l) > 0 else "tief"]
		else:
			why = "Ende %d Felder vom Start" % dist
		status.text = _cur_name() + " · Noch offen · %s · %s" % [km, why]
		status.modulate = Color(1, 0.85, 0.55)
	_update_gap_mark()


func _update_highlights() -> void:
	var quads: Array = []   # [Mittelpunkt, Farbe]
	for i in bad.keys():
		for ce in geo[i].cells:
			quads.append([_cell_center(ce[0], ce[2]), Color(1.0, 0.2, 0.15, 0.45)])
	if cursor >= 0 and cursor < geo.size():
		for k in _sel_indices():
			for ce in geo[k].cells:
				quads.append([_cell_center(ce[0], 0) + Vector3.UP * float(geo[k].y1), Color(1.0, 0.6, 0.15, 0.35)])
	if not preview.is_empty():
		var col := Color(0.3, 1.0, 0.45, 0.45) if preview.ok else Color(1.0, 0.25, 0.2, 0.5)
		for ce in preview.cells:
			quads.append([_cell_center(ce[0], ce[2]), col])
	var im := ImmediateMesh.new()
	if not quads.is_empty():
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for q in quads:
			var p: Vector3 = q[0] + Vector3.UP * 1.2
			var s := C * 0.47
			im.surface_set_color(q[1])
			var a := p + Vector3(-s, 0, -s)
			var b := p + Vector3(s, 0, -s)
			var cc := p + Vector3(s, 0, s)
			var dd := p + Vector3(-s, 0, s)
			for v in [a, b, cc, a, cc, dd]:
				im.surface_set_color(q[1])
				im.surface_add_vertex(v)
		im.surface_end()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = true
		im.surface_set_material(0, m)
	hl_mesh.mesh = im
	# Pfeil an der Andockstelle
	var sk := _socket(cursor)
	var sp := _socket_pos(sk)
	arrow.visible = not (closed and cursor < 0) and tab == "strecke"
	_update_ctx()
	arrow.global_transform = Transform3D(Basis.looking_at(_dir3(sk.h), Vector3.UP), sp + Vector3.UP * 1.5 + _dir3(sk.h) * 6.0)


func _update_ctx() -> void:
	if ctx_bar == null:
		return
	ctx_bar.visible = cursor >= 0 and tab == "strecke"
	hlabel.visible = cursor >= 0 and tab == "strecke"
	if cursor < 0:
		return
	_sync_mods()
	var n := _sel_indices().size()
	var hh: float = mods_h[sel_a]
	var tt: float = mods_t[sel_a]
	var same := true
	for k in _sel_indices():
		if float(mods_h[k]) != hh or float(mods_t[k]) != tt:
			same = false
	var txt := "%d %s markiert" % [n, "Teil" if n == 1 else "Teile"]
	# Was ist das für ein Teil (John): Name und Tunnelart der Markierung
	var names := {}
	var tuns := {}
	for k in _sel_indices():
		names[str(PIECES[pieces[k]].name)] = true
		tuns[_tun_name(k)] = true
	var nm_txt := ", ".join(names.keys()) if names.size() <= 3 else "verschiedene Teile"
	var tn_txt: String = str(tuns.keys()[0]) if tuns.size() == 1 else "gemischt"
	txt = ("%s · %s" % [nm_txt, tn_txt]) if n == 1 else ("%d Teile (%s) · %s" % [n, nm_txt, tn_txt])
	if same:
		var pc: Dictionary = PIECES[pieces[sel_a]]
		var all_turn := true
		for k in _sel_indices():
			if str(PIECES[pieces[k]].kind) != "turn" or float(PIECES[pieces[k]].bank) != float(pc.bank):
				all_turn = false
		var tilt_txt := ""
		if all_turn:
			# Kurve: echte Neigung nach innen (Grundneigung + Einstellung), nie negativ
			tilt_txt = "Neigung %d° nach innen" % int(round(float(pc.bank) + tt * int(pc.d)))
		elif absf(tt) < 0.5:
			tilt_txt = "Neigung 0°"
		else:
			tilt_txt = "Neigung %d° nach %s" % [int(round(absf(tt))), "rechts" if tt > 0.0 else "links"]
		# echte Höhe: Etage (durch „Berg hoch/runter“) plus eigenes Anheben
		var lvl := int(geo[sel_a].start.l)
		var real_h := float(lvl) * H + hh
		var lvl_txt := "" if lvl == 0 else " (Etage %d%s)" % [lvl, "" if absf(hh) < 0.01 else ", angehoben %s m" % _signed(hh)]
		txt += " · Höhe %s m%s · %s" % [_signed(real_h), lvl_txt, tilt_txt]
	ctx_lbl.text = txt
	# Höhe im Bild anzeigen
	var g: Dictionary = geo[cursor]
	hlabel.text = ("%s m" % _signed(float(int(geo[sel_a].start.l)) * H + hh)) if same else "…"
	hlabel.global_position = (g.segs[g.segs.size() - 1].pos as Vector3) + Vector3.UP * 14.0


func _signed(v: float) -> String:
	var t := ("%+.1f" % v).replace(".0", "").replace(".", ",")
	return "0" if v == 0.0 else t


func _make_arrow() -> MeshInstance3D:
	var am := ArrayMesh.new()
	var v := PackedVector3Array([Vector3(0, 0, -9), Vector3(7, 0, 2), Vector3(-7, 0, 2), Vector3(-3, 0, 2), Vector3(3, 0, 2), Vector3(3, 0, 9), Vector3(-3, 0, 2), Vector3(3, 0, 9), Vector3(-3, 0, 9)])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.35, 1.0, 0.5)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = true
	am.surface_set_material(0, m)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _process(dt: float) -> void:
	_t += dt
	if drive != null:
		_drive_pickups(dt)
	if arrow.visible:
		var s := 1.0 + 0.15 * sin(_t * 6.0)
		arrow.scale = Vector3(s, 1, s)
	_update_cam(dt)


# ================================================================== Kamera

func _fit_view() -> void:
	var mn := Vector3(INF, 0, INF)
	var mx := Vector3(-INF, 0, -INF)
	for g in geo:
		for ce in g.cells:
			var p := _cell_center(ce[0], 0)
			mn = Vector3(minf(mn.x, p.x - C), 0, minf(mn.z, p.z - C))
			mx = Vector3(maxf(mx.x, p.x + C), 0, maxf(mx.z, p.z + C))
	cam_center = (mn + mx) * 0.5
	var vs := get_viewport().get_visible_rect().size
	var asp := vs.x / maxf(1.0, vs.y)
	# Platz für Leisten oben und unten lassen
	cam_size = maxf((mx.z - mn.z) * 1.55, (mx.x - mn.x) / asp * 1.2)
	cam_size = clampf(cam_size, 160.0, 4000.0)


func _update_cam(dt: float) -> void:
	if drive != null:
		return
	if tab == "himmel":
		# Himmel-Vorschau: vom Start aus Richtung Erde schauen
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = 65.0
		var f0 := track.frame_at(0.0)
		var az := float(sky.get("p_az", 0.1)) * TAU
		var el := lerpf(deg_to_rad(4.0), deg_to_rad(70.0), float(sky.get("p_el", 0.2)))
		var look := Vector3(sin(az) * cos(el * 0.7), sin(el * 0.7), -cos(az) * cos(el * 0.7))
		var pos := f0.origin + Vector3.UP * 26.0 - Vector3(look.x, 0, look.z).normalized() * 70.0
		cam.global_transform = Transform3D(Basis.looking_at(look, Vector3.UP), pos)
		return
	if mode3d:
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = 55.0
		var dist := cam_size * 0.9
		var off := Vector3(sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), cos(cam_yaw) * cos(cam_pitch)) * dist
		cam.global_transform = Transform3D(Basis.looking_at(-off, Vector3.UP), cam_center + off)
	else:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = cam_size
		# Mitte etwas nach unten verschieben: unten liegt die Teile-Leiste
		cam.global_transform = Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0, 0)), cam_center + Vector3(0, 800, cam_size * 0.12))


func _screen_to_ground(sp: Vector2) -> Vector3:
	var o := cam.project_ray_origin(sp)
	var n := cam.project_ray_normal(sp)
	if absf(n.y) < 1e-4:
		return o
	var t := -o.y / n.y
	return o + n * t


func _pan(delta: Vector2) -> void:
	var vs := get_viewport().get_visible_rect().size
	var k := cam_size / maxf(1.0, vs.y)
	if mode3d:
		# Boden verschieben, passend zur Blickrichtung der Kamera
		var fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
		var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
		k *= 1.3
		cam_center += -right * delta.x * k + fwd * delta.y * k
	else:
		cam_center -= Vector3(delta.x * k, 0, delta.y * k)


func _rotate_cam(dyaw: float, dpitch: float) -> void:
	cam_yaw += dyaw
	cam_pitch = clampf(cam_pitch + dpitch, 0.25, 1.45)


func _zoom(f: float) -> void:
	cam_size = clampf(cam_size * f, 120.0, 4000.0)


# ================================================================== Eingabe auf der Fläche

func _stage_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(0.88)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(1.14)
		return
	# PC: rechte Maustaste gedrückt halten = Kamera drehen und kippen
	if e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_RIGHT) and mode3d and tab != "himmel":
		_rotate_cam(-e.relative.x * 0.006, e.relative.y * 0.004)
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_touch[e.index] = e.position
			if _touch.size() == 1:
				_press_pos = e.position
				_moved = false
			elif _touch.size() == 2:
				var a: Vector2 = _touch.values()[0]
				var b: Vector2 = _touch.values()[1]
				_pinch = a.distance_to(b)
				_ang = (b - a).angle()
				_mid = (a + b) * 0.5
				_moved = true
		else:
			_touch.erase(e.index)
			if _touch.is_empty() and not _moved:
				# Doppeltipp: Stelle in die Mitte holen und näher ran
				var now := Time.get_ticks_msec() / 1000.0
				if now - _last_tap_t < 0.35 and e.position.distance_to(_last_tap_p) < 50.0 and tab != "himmel":
					var p := _screen_to_ground(e.position)
					cam_center = Vector3(p.x, 0.0, p.z)
					_zoom(0.6)
					_last_tap_t = -10.0
					return
				_last_tap_t = now
				_last_tap_p = e.position
				if tab == "deko":
					_tap_deco(e.position)
				elif tab == "strecke":
					_tap(e.position)
	elif e is InputEventScreenDrag:
		var last: Vector2 = _touch.get(e.index, e.position)
		_touch[e.index] = e.position
		if _touch.size() >= 2:
			var a: Vector2 = _touch.values()[0]
			var b: Vector2 = _touch.values()[1]
			var dnow := a.distance_to(b)
			if _pinch > 1.0 and dnow > 1.0:
				_zoom(_pinch / dnow)
			_pinch = dnow
			# zwei Finger drehen = Kamera um die Strecke drehen, zusammen hoch/runter schieben = kippen
			var an := (b - a).angle()
			var mid := (a + b) * 0.5
			if mode3d and tab != "himmel":
				_rotate_cam(wrapf(an - _ang, -PI, PI), (mid.y - _mid.y) * 0.004)   # Drehrichtung wie John sie will (umgekehrt)
			_ang = an
			_mid = mid
		else:
			if e.position.distance_to(_press_pos) > 14.0:
				_moved = true
			if _moved:
				if tab == "himmel":
					# Erde am Himmel verschieben
					var vs := get_viewport().get_visible_rect().size
					var dd: Vector2 = e.position - last
					sky.p_az = fposmod(float(sky.p_az) - dd.x / vs.x * 0.35, 1.0)
					sky.p_el = clampf(float(sky.p_el) + dd.y / vs.y * 0.9 * -1.0, 0.0, 1.0)
					_apply_sky()
					_sync_sliders()
				else:
					_pan(e.position - last)


func _tap(sp: Vector2) -> void:
	# auf dem Bildschirm messen, wo die Fahrbahn wirklich ist (auch hoch oben auf Brücken) – nicht am Boden darunter
	var best := -1
	var bd := 70.0 * (get_viewport().get_visible_rect().size.x / 720.0)
	var bdepth := INF
	for i in geo.size():
		var g: Dictionary = geo[i]
		var pts: Array = [g.E]
		for s in g.segs:
			pts.append(s.pos)
		for k in pts.size() - 1:
			var a: Vector3 = pts[k]
			var b: Vector3 = pts[k + 1]
			for t in [0.0, 0.25, 0.5, 0.75, 1.0]:
				var q := a.lerp(b, t) + Vector3.UP * 0.5
				if cam.is_position_behind(q):
					continue
				var dd := cam.unproject_position(q).distance_to(sp)
				var depth := cam.global_position.distance_to(q)
				# bei Überlappung (Brücke über Strecke) gewinnt das Teil, das näher an der Kamera liegt
				if dd < bd - 6.0 or (dd < bd + 6.0 and depth < bdepth - 5.0):
					bd = minf(bd, dd)
					bdepth = depth
					best = i
	if best >= 0 and cursor >= 0 and Input.is_key_pressed(KEY_SHIFT):
		# Shift: Markierung bis hierher erweitern
		var a := mini(sel_a, best)
		var b := maxi(cursor, best)
		sel_a = a
		cursor = b
	elif best < 0 or (best == cursor and sel_a == cursor):
		cursor = -1
		sel_a = -1
		_say("Neue Teile kommen ans Ende (grüner Pfeil)")
	else:
		cursor = best
		sel_a = best
		_say("%s markiert – ▲▼ heben/senken, ⟲⟳ neigen, ∩ Tunnel, ⚑ Ziel · Testfahrt startet jetzt hier" % PIECES[pieces[cursor]].name)
	_update_highlights()


# Ziehen aus der Leiste: nächste Andockstelle zum Finger suchen
func _drop_target(sp: Vector2) -> int:
	var p := _screen_to_ground(sp)
	var best := pieces.size() - 1
	var bd := INF
	for i in geo.size():
		var q := _socket_pos(geo[i].next)
		var dd := Vector2(q.x - p.x, q.z - p.z).length()
		if dd < bd:
			bd = dd
			best = i
	return best + 1


func drag_over(id: String, sp: Vector2) -> bool:
	var at := _drop_target(sp)
	var list := pieces.duplicate()
	list.insert(at, id)
	_sync_mods()
	var mh := mods_h.duplicate()
	var mt := mods_t.duplicate()
	mh.insert(at, mh[at - 1] if at - 1 < mh.size() else 0.0)
	mt.insert(at, 0.0)
	var ch := _chain(list, mh, mt)
	var cells: Array = ch.geo[at].cells
	preview = {"at": at, "id": id, "ok": not ch.bad.has(at), "cells": cells}
	_update_highlights()
	return true


func drag_drop(id: String, sp: Vector2) -> void:
	var at := _drop_target(sp)
	preview = {}
	add_piece(id, at)


func deco_drop(id: String, sp: Vector2) -> void:
	_place_deco(id, _screen_to_ground(sp))


func drag_end() -> void:
	if not preview.is_empty():
		preview = {}
		_update_highlights()


# ================================================================== Oberfläche

func _style(bg: Color, br: Color, rad := 22) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = br
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(rad)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _btn(t: String, pri := false) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_size_override("font_size", 28)
	b.custom_minimum_size = Vector2(0, 84)
	var n := _style(Color(0.93, 0.41, 0.18) if pri else Color(0.05, 0.06, 0.1, 0.82), Color(1, 0.7, 0.54) if pri else Color(1, 1, 1, 0.25))
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", n)
	b.add_theme_stylebox_override("focus", n)
	b.add_theme_stylebox_override("pressed", _style(Color(0.8, 0.33, 0.12) if pri else Color(0.2, 0.2, 0.26, 0.9), Color(1, 1, 1, 0.5)))
	return b


func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	stage = Control.new()
	stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage.mouse_filter = Control.MOUSE_FILTER_STOP
	stage.set_script(preload("res://builder/stage.gd"))
	stage.set("builder", self)
	ui.add_child(stage)
	stage.gui_input.connect(_stage_input)

	# oben: Menü – Titel – Testfahrt
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 16
	top.offset_right = -16
	top.offset_top = 16
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(top)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	top.add_child(row)
	var bm := _btn("◀ Menü")
	bm.custom_minimum_size.x = 170
	bm.pressed.connect(_to_menu)
	row.add_child(bm)
	# echtes Rennen auf der eigenen Strecke: mit Gegnern, Waffen und Runden
	var br := _btn("⚑ Rennen")
	br.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	br.pressed.connect(_start_race)
	row.add_child(br)
	var bt := _btn("▶ Testfahrt", true)
	bt.custom_minimum_size.x = 220
	bt.pressed.connect(_test_drive)
	row.add_child(bt)
	status = Label.new()
	status.add_theme_font_size_override("font_size", 24)
	status.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	status.add_theme_constant_override("outline_size", 6)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(status)
	msg_lbl = Label.new()
	msg_lbl.add_theme_font_size_override("font_size", 24)
	msg_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	msg_lbl.add_theme_constant_override("outline_size", 6)
	msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_lbl.modulate = Color(1, 0.85, 0.6, 0)
	top.add_child(msg_lbl)

	# unten: Werkzeuge + Teile-Leiste
	var bot := VBoxContainer.new()
	bot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot.offset_left = 10
	bot.offset_right = -10
	bot.offset_bottom = -12
	bot.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bot.add_theme_constant_override("separation", 10)
	bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(bot)
	# Leiste für die Markierung
	var cb := PanelContainer.new()
	cb.add_theme_stylebox_override("panel", _style(Color(0.12, 0.07, 0.03, 0.9), Color(1, 0.62, 0.3, 0.8), 22))
	bot.add_child(cb)
	ctx_bar = cb
	var cv := VBoxContainer.new()
	cb.add_child(cv)
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 6)
	cv.add_child(crow)
	var bprev := _btn("◂")
	bprev.add_theme_font_size_override("font_size", 28)
	bprev.custom_minimum_size = Vector2(90, 44 if TUBE else 56)
	bprev.tooltip_text = "Markierung ein Teil zurück"
	bprev.pressed.connect(func() -> void: move_sel(-1))
	crow.add_child(bprev)
	ctx_lbl = Label.new()
	ctx_lbl.add_theme_font_size_override("font_size", 20)
	ctx_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ctx_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ctx_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ctx_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctx_lbl.modulate = Color(1, 0.85, 0.6)
	crow.add_child(ctx_lbl)
	var bnext := _btn("▸")
	bnext.add_theme_font_size_override("font_size", 28)
	bnext.custom_minimum_size = Vector2(90, 44 if TUBE else 56)
	bnext.tooltip_text = "Markierung ein Teil vor"
	bnext.pressed.connect(func() -> void: move_sel(1))
	crow.add_child(bnext)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 6)
	cv.add_child(ch)
	var cdefs := [["◂+", func() -> void: grow_sel(true), "Markierung nach hinten erweitern"],
		["▲", func() -> void: shift_sel(STEP_H, 0.0), "anheben"],
		["▼", func() -> void: shift_sel(-STEP_H, 0.0), "absenken"],
		["⟲", func() -> void: shift_sel(0.0, -STEP_T), "nach links neigen"],
		["⟳", func() -> void: shift_sel(0.0, STEP_T), "nach rechts neigen"],
		["0", reset_sel, "Höhe und Neigung zurücksetzen"],
		["+▸", func() -> void: grow_sel(false), "Markierung nach vorn erweitern"],
		["⚑", set_finish, "Start und Ziel an dieses Teil legen"],
		["∩", toggle_tunnel, "Tunnel über die Markierung legen oder wegnehmen"]]
	for d in cdefs:
		var b := _btn(d[0])
		b.add_theme_font_size_override("font_size", 30)
		b.custom_minimum_size = Vector2(0, 58 if TUBE else 76)   # tubeOut: flacher, damit mehr Strecke zu sehen ist
		b.tooltip_text = d[2]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(d[1])
		ch.add_child(b)
		if d[0] in ["◂+", "+▸"]:
			# Doppeltipp = alles markieren; gedrückt halten = erst einzeln, dann immer schneller (John)
			var gact: Callable = d[1]
			b.button_down.connect(func() -> void:
				var now := Time.get_ticks_msec()
				if now - _grow_tap < 350:
					select_all()
					_grow_tap = 0
					return
				_grow_tap = now
				_hold_start(gact, true))
			b.button_up.connect(_hold_stop)
		if d[0] in ["▲", "▼", "⟲", "⟳"]:
			# gedrückt halten = wiederholen (für große Höhen nicht 30-mal tippen)
			var act: Callable = d[1]
			b.button_down.connect(func() -> void: _hold_start(act))
			b.button_up.connect(_hold_stop)
	cb.visible = false
	hlabel = Label3D.new()
	hlabel.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hlabel.no_depth_test = true
	hlabel.fixed_size = true
	hlabel.pixel_size = 0.0014
	hlabel.font_size = 40
	hlabel.outline_size = 10
	hlabel.modulate = Color(1, 0.8, 0.5)
	hlabel.visible = false
	world.add_child(hlabel)
	# Leiste für ausgewählte Deko
	var db := PanelContainer.new()
	db.add_theme_stylebox_override("panel", _style(Color(0.12, 0.07, 0.03, 0.9), Color(1, 0.62, 0.3, 0.8), 22))
	bot.add_child(db)
	deco_bar = db
	var dv := VBoxContainer.new()
	db.add_child(dv)
	deco_lbl = Label.new()
	deco_lbl.add_theme_font_size_override("font_size", 20)
	deco_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	deco_lbl.modulate = Color(1, 0.85, 0.6)
	dv.add_child(deco_lbl)
	var dh := HBoxContainer.new()
	dh.add_theme_constant_override("separation", 6)
	dv.add_child(dh)
	# tubeOut: Boost-Felder und Säulen liegen in drei Spuren – Links · Mitte · Rechts statt Drehen/Größe (John)
	var lane_defs := [["◀ Links", func() -> void: deco_lane(-0.5)], ["Mitte", func() -> void: deco_lane(0.0)],
			["Rechts ▶", func() -> void: deco_lane(0.5)], ["✕", deco_delete]]
	for d in (lane_defs if TUBE else [["⟲", func() -> void: deco_turn(-1.0)], ["⟳", func() -> void: deco_turn(1.0)],
			["−", func() -> void: deco_scale(1.0 / 1.25)], ["+", func() -> void: deco_scale(1.25)], ["✕", deco_delete]]):
		var b := _btn(d[0])
		b.add_theme_font_size_override("font_size", 30)
		b.custom_minimum_size = Vector2(0, 76)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(d[1])
		dh.add_child(b)
	db.visible = false
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 8)
	bot.add_child(tools)
	tools_bar = tools
	var defs := [["↶", _undo], ["↷", _redo], ["✕ Löschen", _tool_delete], ["⌂ Übersicht", _fit_view], ["3D", _toggle_3d], ["☰ Strecken", _open_list]]
	for d in defs:
		var b := _btn(d[0])
		b.add_theme_font_size_override("font_size", 24)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if d[0] in ["↶", "↷"]:
			b.add_theme_font_size_override("font_size", 34)   # Zurück / Vor: kurze, große Pfeile
			b.size_flags_horizontal = Control.SIZE_FILL
			b.custom_minimum_size.x = 78
		b.pressed.connect(d[1])
		tools.add_child(b)
		if d[0] == "3D":
			btn_3d = b
	# Reiter: Strecke · Deko · Himmel
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	bot.add_child(tabs)
	# tubeOut: Reiter Strecke · Säulen & Boost (nur Waffensäulen und Boost-Felder, keine Außenwelt – John)
	for t in ([["strecke", "Strecke"], ["deko", "Säulen & Boost"]] if TUBE else [["strecke", "Strecke"], ["deko", "Deko"], ["himmel", "Himmel"]]):
		var b := _btn(t[1])
		b.add_theme_font_size_override("font_size", 26)
		b.custom_minimum_size.y = 70
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key: String = t[0]
		b.pressed.connect(func() -> void: _set_tab(key))
		tabs.add_child(b)
		tab_btns[key] = b
	var pal := PanelContainer.new()
	pal.add_theme_stylebox_override("panel", _style(Color(0.04, 0.05, 0.08, 0.88), Color(1, 0.62, 0.38, 0.6), 26))
	bot.add_child(pal)
	pal_track = pal
	var pv := VBoxContainer.new()
	pal.add_child(pv)
	var ph := Label.new()
	ph.text = "Strecke · antippen = anstecken · ziehen = an die gewünschte Stelle"
	ph.add_theme_font_size_override("font_size", 18)
	ph.modulate = Color(1, 1, 1, 0.6)
	ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(ph)
	var sw := HBoxContainer.new()
	sw.add_theme_constant_override("separation", 6)
	pv.add_child(sw)
	for d in [["add", "＋ Anfügen", false], ["swap", "⇄ Tauschen", true]]:
		var b := _btn(d[1])
		b.add_theme_font_size_override("font_size", 22)
		b.custom_minimum_size.y = 56
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var on: bool = d[2]
		b.pressed.connect(func() -> void: set_swap(on))
		sw.add_child(b)
		swap_btns[d[0]] = b
	var btool := _btn("✦ Werkzeuge")
	btool.add_theme_font_size_override("font_size", 22)
	btool.custom_minimum_size.y = 56
	btool.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btool.pressed.connect(_open_tools)
	if TUBE:
		tun_btn = _btn("∩ Tunnel")
		tun_btn.add_theme_font_size_override("font_size", 22)
		tun_btn.custom_minimum_size.y = 56
		tun_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tun_btn.pressed.connect(func() -> void: set_tun_mode(not tun_mode))
		sw.add_child(tun_btn)
	sw.add_child(btool)
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	if TUBE:
		# tubeOut (John: das Feld unten ragt zu weit ins Bild): Teile in EINER Reihe zum Wischen statt drei Reihen
		var gsc := ScrollContainer.new()
		gsc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		gsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		gsc.scroll_deadzone = 12
		gsc.custom_minimum_size.y = 128
		pv.add_child(gsc)
		grid.columns = 64
		gsc.add_child(grid)
		piece_grid = gsc
	else:
		pv.add_child(grid)
		piece_grid = grid
	if TUBE:
		tun_grid = GridContainer.new()
		tun_grid.columns = TUN_KINDS.size()   # eine Reihe zum Wischen, wie die Teile
		tun_grid.add_theme_constant_override("h_separation", 6)
		tun_grid.add_theme_constant_override("v_separation", 6)
		var tsc := ScrollContainer.new()
		tsc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		tsc.scroll_deadzone = 12
		tsc.custom_minimum_size.y = 64
		tsc.visible = false
		pv.add_child(tsc)
		tsc.add_child(tun_grid)
		_fill_tun_grid()
	# tubeOut: Tunnel-Bauteile weg – Tunnel kommen nur noch über den Reiter „∩ Tunnel“ (passen so auf jedes Teil)
	for id in PALETTE.filter(func(x): return not (TUBE and x in ["wasser", "tunnel", "flachtunnel", "dunkeltunnel"]) and not (not TUBE and x == "dunkeltunnel")):
		var pc := Control.new()
		pc.set_script(preload("res://builder/piece_button.gd"))
		pc.set("builder", self)
		pc.set("piece_id", id)
		grid.add_child(pc)
	# Deko-Leiste
	var pd := PanelContainer.new()
	pd.add_theme_stylebox_override("panel", _style(Color(0.04, 0.05, 0.08, 0.88), Color(1, 0.62, 0.38, 0.6), 26))
	bot.add_child(pd)
	pal_deco = pd
	var pdv := VBoxContainer.new()
	pd.add_child(pdv)
	var pdh := Label.new()
	pdh.text = "Deko · antippen, dann auf die Stelle tippen · oder hinziehen"
	pdh.add_theme_font_size_override("font_size", 18)
	pdh.modulate = Color(1, 1, 1, 0.6)
	pdh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pdv.add_child(pdh)
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 6)
	pdv.add_child(arow)
	for d in [["✦ Automatisch verteilen", func() -> void: auto_deco()], ["Auto-Deko weg", func() -> void: clear_auto_deco()]]:
		var ab := _btn(d[0])
		ab.add_theme_font_size_override("font_size", 22)
		ab.custom_minimum_size.y = 56
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ab.pressed.connect(d[1])
		arow.add_child(ab)
		auto_btns.append(ab)
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 6)
	pdv.add_child(mrow)
	for d in [["− Weniger", -1], ["+ Mehr", 1]]:
		var mb := _btn(d[0])
		mb.add_theme_font_size_override("font_size", 22)
		mb.custom_minimum_size.y = 52
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var dvv: int = d[1]
		mb.pressed.connect(func() -> void: auto_amount(dvv))
		mrow.add_child(mb)
		auto_btns.append(mb)
	deco_grid = GridContainer.new()
	deco_grid.columns = 5
	deco_grid.add_theme_constant_override("h_separation", 6)
	deco_grid.add_theme_constant_override("v_separation", 6)
	pdv.add_child(deco_grid)
	# Himmel-Leiste
	var ps := PanelContainer.new()
	ps.add_theme_stylebox_override("panel", _style(Color(0.04, 0.05, 0.08, 0.88), Color(1, 0.62, 0.38, 0.6), 26))
	bot.add_child(ps)
	pal_sky = ps
	var psv := VBoxContainer.new()
	psv.add_theme_constant_override("separation", 6)
	ps.add_child(psv)
	var wrow := HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 8)
	psv.add_child(wrow)
	var wl := Label.new()
	wl.text = "Welt"
	wl.add_theme_font_size_override("font_size", 24)
	wl.custom_minimum_size.x = 90
	wrow.add_child(wl)
	for w in [["mond", "Mond"], ["stadt", "Stadt"]]:
		var b := _btn(w[1])
		b.custom_minimum_size.y = 66
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key: String = w[0]
		b.pressed.connect(func() -> void: set_world(key))
		wrow.add_child(b)
		world_btns[key] = b
	# Zurück/Vor auch im Himmel-Reiter (die Werkzeugleiste ist hier ausgeblendet, John)
	for ud in [["↶", _undo], ["↷", _redo]]:
		var ub := _btn(ud[0])
		ub.custom_minimum_size = Vector2(72, 66)
		ub.add_theme_font_size_override("font_size", 30)
		ub.pressed.connect(ud[1])
		wrow.add_child(ub)
	var sg := GridContainer.new()
	sg.columns = 2
	sg.add_theme_constant_override("h_separation", 18)
	sg.add_theme_constant_override("v_separation", 2)
	psv.add_child(sg)
	for d in [["p_size", "Erde: Größe"], ["p_bright", "Erde: Helligkeit"], ["p_az", "Erde: Richtung"], ["p_el", "Erde: Höhe"],
			["haze", "Dunst"], ["stars", "Sterne"], ["tod", "Tageszeit"], ["sun_az", "Sonnenrichtung"], ["dust", "Rennen: Partikel in der Luft"]]:
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lb := Label.new()
		lb.text = d[1]
		lb.add_theme_font_size_override("font_size", 20)
		lb.modulate = Color(1, 1, 1, 0.8)
		vb.add_child(lb)
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.005
		sl.custom_minimum_size = Vector2(0, 48)
		var key: String = d[0]
		sl.value_changed.connect(func(v: float) -> void: _sky_slider(key, v))
		sl.drag_ended.connect(func(_c: bool) -> void: _save())
		_safe_slider(sl)
		vb.add_child(sl)
		sg.add_child(vb)
		sliders[key] = [sl, lb]
	var sh := Label.new()
	sh.text = "Tipp: Wisch über den Himmel, um die Erde zu verschieben"
	sh.add_theme_font_size_override("font_size", 18)
	sh.modulate = Color(1, 1, 1, 0.55)
	sh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	psv.add_child(sh)


# ================================================================== Reiter, Deko, Himmel

func _set_tab(t: String) -> void:
	tab = t
	placing = ""
	pal_track.visible = t == "strecke"
	pal_deco.visible = t == "deko"
	pal_sky.visible = t == "himmel"
	tools_bar.visible = t != "himmel"
	ctx_bar.visible = t == "strecke" and cursor >= 0
	hlabel.visible = t == "strecke" and cursor >= 0
	deco_bar.visible = t == "deko" and deco_sel >= 0
	arrow.visible = t == "strecke" and not (closed and cursor < 0)
	for k in tab_btns:
		var b: Button = tab_btns[k]
		var on: bool = k == t
		var st := _style(Color(0.93, 0.41, 0.18) if on else Color(0.05, 0.06, 0.1, 0.82), Color(1, 0.7, 0.54) if on else Color(1, 1, 1, 0.25))
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st)
		b.add_theme_stylebox_override("focus", st)
	if t == "deko":
		_fill_deco_palette()
		_say("Deko antippen und dann auf die Stelle tippen – sie stellt sich von selbst richtig hin")
	elif t == "himmel":
		_sync_sliders()
		_say("Himmel: Welt, Erde und Licht einstellen")
	if t != "deko":
		deco_sel = -1
		_update_sel_ring()
	_update_highlights()


func _fill_deco_palette() -> void:
	if deco_grid == null:
		return
	for c in deco_grid.get_children():
		c.queue_free()
	for id in (["boostpad", "waffe"] if TUBE else DecoLib.WORLD[str(sky.get("world", "mond"))]):
		var b := Control.new()
		b.set_script(preload("res://builder/deco_button.gd"))
		b.set("builder", self)
		b.set("deco_id", id)
		b.set("active", id == placing)
		deco_grid.add_child(b)


func pick_deco(id: String) -> void:
	placing = "" if placing == id else id
	for b in deco_grid.get_children():
		b.set("active", b.get("deco_id") == placing)
		b.queue_redraw()
	if placing != "":
		_say("Jetzt auf die Stelle tippen, wo %s hin soll – oder oben „verteilen“ für die ganze Strecke" % _deco_article(placing))
	_update_auto_btns()


# Welcher Deko-Typ gerade gemeint ist (in der Leiste gewählt oder auf der Strecke angetippt) – sonst "" = alles
func _auto_type() -> String:
	if placing != "":
		return placing
	if deco_sel >= 0 and deco_sel < decos.size():
		return str(decos[deco_sel].id)
	return ""


const PLURAL := {"boostpad": "Boost-Felder", "waffe": "Waffensäulen", "rakete": "Raketen", "schuessel": "Schüsseln",
	"habitat": "Habitate", "antenne": "Antennen", "felsen": "Felsen", "tribuene": "Tribünen", "zielbogen": "Zielbögen",
	"lampe": "Lampen", "werbetafel": "Werbetafeln", "tonne": "Tonnen", "kegel": "Kegel", "baum": "Bäume",
	"hochhaus": "Hochhäuser", "luftschiff": "Luftschiffe"}


func _update_auto_btns() -> void:
	if auto_btns.size() < 2:
		return
	var t := _auto_type()
	if t == "" or t == "zielbogen":
		auto_btns[0].text = "✦ Alles automatisch verteilen"
		auto_btns[1].text = "Auto-Deko weg"
	else:
		auto_btns[0].text = "✦ %s verteilen" % PLURAL.get(t, t)
		auto_btns[1].text = "Alle %s weg" % PLURAL.get(t, t)
	if auto_btns.size() >= 4:
		var w: String = "" if (t == "" or t == "zielbogen") else " " + str(PLURAL.get(t, t))
		auto_btns[2].text = "− Weniger" + w
		auto_btns[3].text = "+ Mehr" + w


func _deco_article(id: String) -> String:
	var nm := str(DecoLib.CAT[id].name)
	if id in ["rakete", "schuessel", "antenne", "tribuene", "lampe", "werbetafel", "tonne"]:
		return "die " + nm
	if id in ["habitat", "hochhaus", "luftschiff"]:
		return "das " + nm
	return "der " + nm


# Weniger/Mehr: mit gewähltem Typ (z. B. Waffensäulen) dessen Anzahl ±1, sonst die Dichte von allem – dann gleich neu verteilen
func auto_amount(dv: int) -> void:
	if track.get_length() < 60.0:
		_say("Erst ein Stück Strecke bauen")
		return
	var t := _auto_type()
	if t == "zielbogen":
		t = ""
	if t != "":
		var cur := 0
		for e in decos:
			if str(e.id) == t:
				cur += 1
		var step := 1 if str(DecoLib.CAT[t].rule) != "ground" or float(DecoLib.CAT[t].h) > 20.0 else 2
		auto_n[t] = clampi(int(auto_n.get(t, cur)) + dv * step, 0, 40)
		auto_deco()
		var now := 0
		for e in decos:
			if str(e.id) == t:
				now += 1
		_say("%s: %d – nochmal Weniger/Mehr zum Feinjustieren" % [PLURAL.get(t, t), now])
	else:
		auto_den = clampf(auto_den + 0.25 * float(dv), 0.25, 2.5)
		auto_deco()
		_say("Deko-Menge: %d %% – nochmal Weniger/Mehr zum Feinjustieren" % int(round(auto_den * 100.0)))


# Knopf „Automatisch verteilen“: würfelt neue Deko für die ganze Strecke; selbst gesetzte bleibt stehen
func auto_deco() -> void:
	if track.get_length() < 60.0:
		_say("Erst ein Stück Strecke bauen")
		return
	var only := _auto_type()
	if only == "zielbogen":
		only = ""
	_push_undo()
	var keep: Array = []
	for e in decos:
		if only != "":
			if e.id != only:
				keep.append(e)   # nur dieser Typ wird neu verteilt (auch selbst gesetzte davon)
		elif not bool(e.get("auto", false)):
			keep.append(e)
	var avoid: Array = []
	for i in pieces.size():
		if _is_tunnel(i):
			var g: Dictionary = geo[i]
			avoid.append([track.closest_offset(g.E), track.closest_offset(g.segs[g.segs.size() - 1].pos)])
	var neu := DecoLib.auto(track, str(sky.get("world", "mond")), randi(), avoid, keep, only, auto_den, auto_n)
	if TUBE:
		neu = neu.filter(func(e): return str(e.id) in ["boostpad", "waffe"])   # tubeOut: nur Säulen und Boost
	decos = keep + neu
	deco_sel = -1
	if only != "":
		_rebuild()
		_update_sel_ring()
		_update_deco_bar()
		_save()
		_say("%d %s neu verteilt – nochmal drücken = neu würfeln" % [neu.size(), PLURAL.get(only, only)])
		return
	_rebuild()
	_update_sel_ring()
	_update_deco_bar()
	_save()
	_say("%d Deko-Teile verteilt – nochmal drücken = neu würfeln · antippen = versetzen" % neu.size())


func clear_auto_deco() -> void:
	var only := _auto_type()
	if only == "zielbogen":
		only = ""
	var keep: Array = []
	for e in decos:
		if only != "":
			if e.id != only:
				keep.append(e)
		elif not bool(e.get("auto", false)):
			keep.append(e)
	if keep.size() == decos.size():
		_say("Keine automatische Deko da")
		return
	_push_undo()
	decos = keep
	deco_sel = -1
	_rebuild()
	_update_sel_ring()
	_update_deco_bar()
	_save()
	placing = ""
	_update_auto_btns()
	_say("Alle %s entfernt" % PLURAL.get(only, only) if only != "" else "Automatische Deko entfernt – deine eigene bleibt")


func deco_lane(v: float) -> void:
	if deco_sel < 0 or deco_sel >= decos.size():
		return
	_push_undo()
	decos[deco_sel].lat = v
	decos[deco_sel].mode = "track"
	_rebuild()
	_rebuild_decos()
	_update_sel_ring()
	_update_deco_bar()
	_save()
	_say(["Links", "Mitte", "Rechts"][int(round(v * 2.0)) + 1])


func _place_deco(id: String, p: Vector3) -> void:
	_push_undo()
	var ne: Dictionary = DecoLib.place(track, id, p)
	if TUBE and id in ["boostpad", "waffe"] and str(ne.get("mode", "")) == "track":
		ne.lat = clampf(snappedf(float(ne.get("lat", 0.0)), 0.5), -0.5, 0.5)   # tubeOut: auf links/mitte/rechts einrasten
	decos.append(ne)
	deco_sel = decos.size() - 1
	if id == "boostpad":
		_rebuild()
	else:
		_rebuild_decos()
	_update_deco_bar()
	_save()


func _tap_deco(sp: Vector2) -> void:
	var p := _screen_to_ground(sp)
	if placing != "":
		_place_deco(placing, p)
		placing = ""
		for b in deco_grid.get_children():
			b.set("active", false)
			b.queue_redraw()
		return
	# vorhandene Deko antippen
	var best := -1
	var bd := INF
	for k in decos.size():
		var xf := DecoLib.resolve(track, decos[k])
		var rr := float(DecoLib.CAT[decos[k].id].r) * float(decos[k].get("sc", 1.0)) + 6.0
		var dd := Vector2(xf.origin.x - p.x, xf.origin.z - p.z).length()
		if dd < rr and dd < bd:
			bd = dd
			best = k
	if best < 0 and deco_sel >= 0:
		# ausgewählte Deko an die angetippte Stelle versetzen
		_push_undo()
		var old: Dictionary = decos[deco_sel]
		var ne := DecoLib.place(track, old.id, p)
		ne.rot = old.get("rot", 0.0)
		ne.sc = old.get("sc", 1.0)
		decos[deco_sel] = ne
		if old.id == "boostpad":
			_rebuild()
		else:
			_rebuild_decos()
		_update_deco_bar()
		_save()
		return
	if best == deco_sel:
		best = -1   # nochmal antippen = abwählen
	deco_sel = best
	_update_sel_ring()
	_update_deco_bar()


func _update_deco_bar() -> void:
	deco_bar.visible = tab == "deko" and deco_sel >= 0
	_update_auto_btns()
	if deco_sel >= 0:
		var e: Dictionary = decos[deco_sel]
		if str(DecoLib.CAT[e.id].rule) == "onroad" or (str(DecoLib.CAT[e.id].rule) == "road" and str(e.get("mode", "")) == "track"):
			var lat := float(e.get("lat", 0.0))
			var side := "Mitte" if absf(lat) < 0.1 else ("links" if lat < 0.0 else "rechts")
			deco_lbl.text = ("%s · %s · Spur wählen · woanders hintippen = versetzen" if TUBE else "%s · %s · ⟲⟳ schieben · woanders hintippen = versetzen") % [DecoLib.CAT[e.id].name, side]
		else:
			deco_lbl.text = "%s · Größe %d %% · woanders hintippen = versetzen" % [DecoLib.CAT[e.id].name, roundi(float(e.get("sc", 1.0)) * 100.0)]
	_update_sel_ring()


func deco_turn(dirn: float) -> void:
	if deco_sel < 0:
		return
	_push_undo()
	var e: Dictionary = decos[deco_sel]
	if str(e.get("mode", "")) == "track" and str(DecoLib.CAT[e.id].rule) in ["onroad", "road"]:
		# auf der Fahrbahn: ⟲⟳ schieben nach links/rechts
		e.lat = clampf(float(e.get("lat", 0.0)) + dirn * 0.2, -0.8, 0.8)
		if e.id == "boostpad":
			_rebuild()
		else:
			_rebuild_decos()
		_update_deco_bar()
		_save()
		return
	decos[deco_sel].rot = float(decos[deco_sel].get("rot", 0.0)) + dirn * PI * 0.25
	_rebuild_decos()
	_save()


func deco_scale(f: float) -> void:
	if deco_sel < 0:
		return
	_push_undo()
	decos[deco_sel].sc = clampf(float(decos[deco_sel].get("sc", 1.0)) * f, 0.3, 4.0)
	_rebuild_decos()
	_update_deco_bar()
	_save()


func deco_delete() -> void:
	if deco_sel < 0:
		_say("Erst eine Deko antippen")
		return
	_push_undo()
	var was_pad: bool = decos[deco_sel].id == "boostpad"
	decos.remove_at(deco_sel)
	deco_sel = -1
	if was_pad:
		_rebuild()
	else:
		_rebuild_decos()
	_update_deco_bar()
	_save()


func _tool_delete() -> void:
	if tab == "deko":
		deco_delete()
	else:
		delete_piece()


func set_world(w: String) -> void:
	if str(sky.get("world", "")) == w:
		return
	_push_undo()
	sky.world = w
	_apply_sky()
	_sync_sliders()
	_fill_deco_palette()
	_save()
	_say("Welt: %s" % ("Mond" if w == "mond" else "Stadt"))


func _sky_slider(key: String, v: float) -> void:
	if _syncing:
		return
	sky[key] = v
	_apply_sky()


var _syncing := false


func _sync_sliders() -> void:
	if sliders.is_empty():
		return
	_syncing = true
	var moon := str(sky.get("world", "mond")) == "mond"
	for k in sliders:
		(sliders[k][0] as HSlider).value = float(sky.get(k, 0.5))
		var lb: Label = sliders[k][1]
		lb.text = lb.text.replace("Erde", "Mond") if not moon else lb.text.replace("Mond", "Erde")
	for k in world_btns:
		var b: Button = world_btns[k]
		var on: bool = k == str(sky.get("world", "mond"))
		var st := _style(Color(0.93, 0.41, 0.18) if on else Color(0.05, 0.06, 0.1, 0.82), Color(1, 0.7, 0.54) if on else Color(1, 1, 1, 0.25))
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st)
		b.add_theme_stylebox_override("focus", st)
	_syncing = false


var msg_lbl: Label
var btn_3d: Button
var _msg_t := 0.0
var _new_armed := 0.0


func _say(t: String) -> void:
	msg_lbl.text = t
	msg_lbl.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(2.6)
	tw.tween_property(msg_lbl, "modulate:a", 0.0, 0.6)


func _toggle_3d() -> void:
	mode3d = not mode3d
	btn_3d.text = "2D" if mode3d else "3D"
	_say("3D: ein Finger schiebt · zwei Finger drehen, kippen, zoomen · Doppeltipp holt ran" if mode3d else "Draufsicht")


func _ask_new() -> void:
	if Time.get_ticks_msec() / 1000.0 - _new_armed < 3.0:
		new_track()
		_new_armed = 0.0
	else:
		_new_armed = Time.get_ticks_msec() / 1000.0
		_say("Nochmal „Neu“ tippen, um neu anzufangen (Zurück geht danach auch noch)")


func _sfx_click() -> void:
	pass


# ================================================================== Testfahrt

func _test_drive() -> void:
	if drive != null:
		return
	if pieces.size() < 2:
		_say("Erst ein paar Teile anstecken")
		return
	var d := _make_data()
	d.mesh_step = 1.5
	var td: Node3D = load("res://addons/antigrav_track_editor/testdrive/test_drive.tscn").instantiate()
	td.set("embedded", true)
	td.set("data_override", d)
	# Ist ein Teil markiert, startet die Testfahrt genau dort – so musst du nicht jedes Mal die ganze Runde fahren
	var so := 0.0
	if cursor >= 0 and sel_a >= 0 and sel_a < geo.size():
		if stop_off >= 0.0 and sel_a == stop_piece and cursor == stop_piece:
			so = maxf(0.0, stop_off - 10.0)   # genau da weiter, wo du angehalten hast
		else:
			so = maxf(0.0, d.curve.get_closest_offset(geo[sel_a].E) - 15.0)
	_clear_stop_mark()
	td.set("start_override", so)
	td.set("skip_env", true)
	ui.visible = false
	world.visible = false
	drive = td
	add_child(td)
	td.connect("closed", _end_drive)


# Waffensäulen in der Testfahrt: durchfliegen = einsammeln (Waffen selbst gibt es erst im echten Rennen)
func _drive_pickups(dt: float) -> void:
	var gl = drive.get("glider")
	if gl == null:
		return
	var gp: Vector3 = (gl as Node3D).global_position
	for n in deco_root.get_children():
		if not n.has_meta("deco_index") or n.name != "waffe":
			continue
		var k: int = n.get_meta("deco_index")
		var cd := float(_pick_cd.get(k, 0.0))
		if cd > 0.0:
			cd -= dt
			_pick_cd[k] = cd
			(n as Node3D).visible = cd <= 0.0
			continue
		var d := (n as Node3D).global_position - gp
		if Vector2(d.x, d.z).length() < 3.2 and absf(d.y) < 6.0:
			_pick_cd[k] = 3.0
			(n as Node3D).visible = false
			drive.call("_say", "Waffe eingesammelt!")


func _end_drive() -> void:
	if drive == null:
		return
	var gl = drive.get("glider")
	var has_stop := false
	var gp := Vector3.ZERO
	var fwd := Vector3.FORWARD
	if gl != null and is_instance_valid(gl):
		gp = (gl as Node3D).global_position
		fwd = -(gl as Node3D).global_basis.z
		has_stop = true
	drive.queue_free()
	drive = null
	_pick_cd.clear()
	for n in deco_root.get_children():
		(n as Node3D).visible = true
	world.visible = true
	ui.visible = true
	cam.make_current()
	if has_stop:
		_show_stop(gp, fwd)


# Nach der Testfahrt: genau dort hinschauen, wo du angehalten hast, und das Teil dort markieren
func _show_stop(gp: Vector3, fwd: Vector3) -> void:
	var best := -1
	var bd := INF
	for i in geo.size():
		var g: Dictionary = geo[i]
		var pts: Array = [g.E]
		for sg in g.segs:
			pts.append(sg.pos)
		for k in pts.size() - 1:
			var a: Vector3 = pts[k]
			var b: Vector3 = pts[k + 1]
			for t in [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]:
				var dd := a.lerp(b, t).distance_to(gp)
				if dd < bd:
					bd = dd
					best = i
	if best < 0:
		return
	if tab != "strecke":
		_set_tab("strecke")
	cursor = best
	sel_a = best
	stop_piece = best
	stop_off = track.closest_offset(gp)
	_update_highlights()
	# Kamera dorthin, in 3D von hinten in Fahrtrichtung
	cam_center = Vector3(gp.x, 0.0, gp.z)
	cam_size = 220.0
	var fh := Vector3(fwd.x, 0.0, fwd.z)
	if fh.length() > 0.1:
		fh = fh.normalized()
		cam_yaw = atan2(-fh.x, -fh.z)
	# Markierung: Leuchtpfeil in Fahrtrichtung + Schild
	_clear_stop_mark()
	stop_mark = Node3D.new()
	stop_mark.name = "StopMark"
	add_child(stop_mark)
	var f := track.frame_at(stop_off)
	stop_mark.global_transform = Transform3D(f.basis, f.origin + f.basis.y * 0.6)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.2)
	mat.no_depth_test = true
	mat.render_priority = 10
	var arrow_m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 5.0
	cm.height = 11.0
	cm.radial_segments = 3
	arrow_m.mesh = cm
	arrow_m.material_override = mat
	arrow_m.rotation = Vector3(-PI * 0.5, 0, 0)   # Spitze zeigt in Fahrtrichtung (-Z)
	arrow_m.scale = Vector3(1, 1, 0.25)
	stop_mark.add_child(arrow_m)
	var pin := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.35
	pm.bottom_radius = 0.35
	pm.height = 14.0
	pin.mesh = pm
	pin.material_override = mat
	pin.position = Vector3(0, 7.0, 0)
	stop_mark.add_child(pin)
	var lb := Label3D.new()
	lb.text = "Hier angehalten"
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.fixed_size = true
	lb.pixel_size = 0.0011
	lb.font_size = 40
	lb.outline_size = 12
	lb.modulate = Color(1.0, 0.9, 0.3)
	lb.position = Vector3(0, 15.5, 0)
	stop_mark.add_child(lb)
	_say("Hier hast du angehalten – %s ist markiert. Testfahrt geht genau hier weiter" % PIECES[pieces[best]].name)


func _clear_stop_mark() -> void:
	if stop_mark != null and is_instance_valid(stop_mark):
		stop_mark.queue_free()
	stop_mark = null


## auto = vom Hauptmenü nur zum Neuberechnen hier durchgereicht; sonst hat man im Baukasten auf „Rennen“ getippt
func _start_race(auto := false) -> void:
	if drive != null:
		return
	if not closed:
		_say("Für ein Rennen muss die Strecke ein geschlossener Rundkurs sein")
		return
	if not bad.is_empty():
		_say("Erst die rot markierten Überschneidungen lösen")
		return
	# Ladeanzeige (John: man tippte und sah nichts) – erst zeichnen lassen, dann speichern und wechseln
	var cl := CanvasLayer.new()
	cl.layer = 100
	add_child(cl)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.92)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	cl.add_child(bg)
	var lb := Label.new()
	lb.text = "LOADING RACE …"
	lb.add_theme_font_size_override("font_size", 40)
	lb.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	lb.set_anchors_preset(Control.PRESET_FULL_RECT)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cl.add_child(lb)
	await get_tree().process_frame
	await get_tree().process_frame
	if _save_timer != null:
		_save_timer.stop()
	_save_now()
	var M: GDScript = load("res://main.gd")
	M.set("custom_on", true)
	M.set("restart", true)   # im Spiel gleich losfahren
	M.set("tun_built", not auto)   # tubeOut: aus dem Baukasten heraus die Tunnel so zeigen, wie sie gebaut sind
	get_tree().change_scene_to_file("res://main.tscn")


func _to_menu() -> void:
	if _save_timer != null:
		_save_timer.stop()
	_save_now()
	get_tree().change_scene_to_file("res://main.tscn")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and drive == null:
		_to_menu()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_flush_save()   # App geht in den Hintergrund: nichts verlieren


func _unhandled_input(e: InputEvent) -> void:
	if drive != null:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_Z and e.ctrl_pressed:
			_undo()
		elif e.keycode == KEY_UP and cursor >= 0:
			shift_sel(STEP_H, 0.0)
		elif e.keycode == KEY_DOWN and cursor >= 0:
			shift_sel(-STEP_H, 0.0)
		elif e.keycode == KEY_LEFT and cursor >= 0:
			shift_sel(0.0, -STEP_T)
		elif e.keycode == KEY_RIGHT and cursor >= 0:
			shift_sel(0.0, STEP_T)
		elif e.keycode == KEY_Q and mode3d:
			_rotate_cam(0.15, 0.0)
		elif e.keycode == KEY_E and mode3d:
			_rotate_cam(-0.15, 0.0)
		elif e.keycode in [KEY_DELETE, KEY_BACKSPACE]:
			if tab == "deko":
				deco_delete()
			else:
				delete_piece()
		elif e.keycode == KEY_ESCAPE:
			_to_menu()


# ================================================================== Speichern

# Speichern sammelt sich: erst wenn 0,7 s nichts mehr geändert wurde, wird geschrieben (Bauplan, Kurve, Rennversion).
# Sonst hängt das Handy bei jedem Tipp auf ⟳ oder ▲ (gemessen: Speichern + Rennversion ≈ Hälfte der Zeit pro Tipp).
var _save_timer: Timer = null


func _save() -> void:
	if _save_timer == null:
		_save_timer = Timer.new()
		_save_timer.one_shot = true
		_save_timer.wait_time = 0.7
		_save_timer.timeout.connect(_save_now)
		add_child(_save_timer)
	_save_timer.start()


func _flush_save() -> void:
	if _save_timer != null and not _save_timer.is_stopped():
		_save_timer.stop()
		_save_now()


func _save_now() -> void:
	DirAccess.make_dir_recursive_absolute(_tdir())
	var f := FileAccess.open(_save_file(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"v": 3, "pieces": pieces, "h": mods_h, "t": mods_t, "tun": mods_tun, "decos": decos, "sky": sky, "start": start_piece, "auto_den": auto_den, "auto_n": auto_n}))
		f.close()
	if not geo.is_empty():
		ResourceSaver.save(_make_data(), _tdir() + "strecke.tres")
	_export_race()


# Rennversion: die Form bleibt, die Strecke wird so groß wie die festen Strecken des Spiels (Baukasten-Felder sind eng wie eine
# Carrera-Bahn – im Rennen wirkte das viel zu klein, John). Rundenlänge auf ein Vielfaches von 70 gerundet (so liegen die
# Feld-Plätze des Spiels in jeder Runde gleich), mindestens 420.
func _export_race() -> void:
	var L := track.get_length()
	var out := {"v": RACE_VER, "closed": closed and bad.is_empty() and L > 100.0, "name": _cur_name()}
	if not out.closed:
		var f0 := FileAccess.open(RACE_FILE, FileAccess.WRITE)
		if f0:
			f0.store_var(out)
			f0.close()
		return
	var skm := SkyLib.merged(sky)
	var scl := lerpf(0.8, 2.0, float(skm.get("r_size", 0.333)))   # Regler „Rennen: Streckengröße“
	var lap := maxf(420.0, roundf(L * scl / 70.0) * 70.0)
	var k := lap / L
	var CSZ := 0.5
	var n := int(lap / CSZ)
	var cc := PackedVector3Array()
	var cf := PackedVector3Array()
	var cr := PackedVector3Array()
	var cu := PackedVector3Array()
	var cb := PackedFloat32Array()
	var cw := PackedFloat32Array()
	for i in n:
		var o := float(i) * CSZ / k
		var f := track.frame_at(o)
		cc.append(f.origin * k)
		cf.append(-f.basis.z.normalized())
		cr.append(f.basis.x.normalized())
		cu.append(f.basis.y.normalized())
		cb.append(asin(clampf(f.basis.x.normalized().y, -1.0, 1.0)))
		cw.append(track.width_at(o) / W)   # Breiten-Regler steckt schon in der Baukasten-Strecke
	# Krümmung in Rennmetern (+ = nach links), leicht geglättet
	var ck := PackedFloat32Array()
	ck.resize(n)
	for i in n:
		var a := cf[posmod(i - 4, n)]
		var b := cf[posmod(i + 4, n)]
		var ah := Vector2(a.x, a.z).normalized()
		var bh := Vector2(b.x, b.z).normalized()
		var ang := ah.angle_to(bh)   # Godot 2D: + = im Uhrzeigersinn in (x,z) = nach rechts gesehen von oben? → unten geprüft
		ck[i] = ang / (8.0 * CSZ)
	# Vorzeichen prüfen: zeigt die Kurve zur linken Seite (-rr), muss ck positiv sein
	var votes := 0.0
	for i in range(0, n, 10):
		var d := cf[posmod(i + 4, n)] - cf[posmod(i - 4, n)]
		votes += signf(ck[i]) * signf(-d.dot(cr[i])) * absf(ck[i])
	if votes < 0.0:
		for i in n:
			ck[i] = -ck[i]
	# Kurven-Einfahrt weich machen wie auf den festen Strecken: Baukasten-Teile stoßen mit einem Knick aneinander, die
	# Kurve „packt“ dort schlagartig zu (gemessen: 7× ruckartiger als die Stadt). Gleitender Mittelwert über ±10 Rennmeter.
	var ks := PackedFloat32Array()
	ks.resize(n)
	var win := int(10.0 / CSZ)
	for i in n:
		var acc := 0.0
		var wsum := 0.0
		for j in range(-win, win + 1):
			var wgt := 1.0 - absf(float(j)) / float(win + 1)
			acc += ck[posmod(i + j, n)] * wgt
			wsum += wgt
		ks[i] = acc / wsum
	ck = ks
	var tun: Array = []
	for i in pieces.size():
		if _is_tunnel(i):
			var g: Dictionary = geo[i]
			var o0 := track.closest_offset(g.E) * k + 20.0
			var o1 := track.closest_offset(g.segs[g.segs.size() - 1].pos) * k + 20.0
			if o1 < o0:
				o1 = 20.0 + lap
			tun.append([o0, o1, _tstyle(i)])
	# zusammenhängende Tunnelstücke zusammenfassen
	tun.sort_custom(func(x, y): return float(x[0]) < float(y[0]))
	var tm: Array = []
	for t in tun:
		if not tm.is_empty() and float(t[0]) <= float(tm[tm.size() - 1][1]) + 1.0 and int(tm[tm.size() - 1][2]) == int(t[2]):
			tm[tm.size() - 1][1] = maxf(float(tm[tm.size() - 1][1]), float(t[1]))
		else:
			tm.append([float(t[0]), float(t[1]), int(t[2])])
	# Wasser (John): die Fahrbahn endet, man gleitet über einen See – im Rennen geht ein zusammenhängender Abschnitt
	var wat: Array = []
	var wi := 0
	while wi < pieces.size():
		if bool(PIECES[pieces[wi]].get("water", false)):
			var wa := wi
			while wi + 1 < pieces.size() and bool(PIECES[pieces[wi + 1]].get("water", false)):
				wi += 1
			var gb: Dictionary = geo[wi]
			var w0 := track.closest_offset(geo[wa].E) * k + 20.0
			var w1 := track.closest_offset(gb.segs[gb.segs.size() - 1].pos) * k + 20.0
			if w1 > w0 + 4.0:
				wat = [w0, w1]
				break
		wi += 1
	var dl: Array = []
	for e in decos:
		var d: Dictionary = (e as Dictionary).duplicate()
		if str(d.get("mode", "abs")) == "track":
			d.z = float(d.get("off", 0.0)) * k + 20.0
		else:
			d.x = float(d.get("x", 0.0)) * k
			d.z = float(d.get("z", 0.0)) * k
		dl.append(d)
	var piers: Array = []
	var o2 := 10.0
	while o2 < L:
		var f2 := track.frame_at(o2)
		if f2.origin.y > 2.5:
			piers.append(f2.origin * k)
		o2 += 22.0
	out.merge({"k": k, "lap": lap, "len": L, "cc": cc, "cf": cf, "cr": cr, "cu": cu, "ck": ck, "cb": cb, "cw": cw, "tun": tm, "wat": wat, "laps": int(sky.get("laps", 0)), "name": _cur_name(),
		"decos": dl, "sky": SkyLib.merged(sky), "piers": piers})
	var f := FileAccess.open(RACE_FILE, FileAccess.WRITE)
	if f:
		f.store_var(out)
		f.close()


func _load() -> void:
	pieces = EXAMPLE.duplicate()
	decos = [{"id": "zielbogen", "mode": "track", "off": 6.0, "rot": 0.0, "sc": 1.0},
		{"id": "tribuene", "mode": "track", "off": 30.0, "side": -1.0, "rot": 0.0, "sc": 1.0},
		{"id": "schuessel", "mode": "abs", "x": 190.0, "z": -110.0, "rot": 0.0, "sc": 1.0},
		{"id": "rakete", "mode": "abs", "x": -90.0, "z": -60.0, "rot": 0.0, "sc": 1.0}]
	sky = {}
	auto_den = 1.0
	auto_n = {}
	start_piece = 0
	mods_h = []
	mods_t = []
	mods_tun = []
	if FileAccess.file_exists(_save_file()):
		var j = JSON.parse_string(FileAccess.get_file_as_string(_save_file()))
		if j is Dictionary and j.get("decos") is Array:
			decos = (j.decos as Array).duplicate(true)
		if j is Dictionary and j.has("start"):
			start_piece = int(j.start)
		if j is Dictionary and j.has("auto_den"):
			auto_den = float(j.auto_den)
		if j is Dictionary and j.get("auto_n") is Dictionary:
			auto_n = (j.auto_n as Dictionary).duplicate()
		if j is Dictionary and j.get("sky") is Dictionary:
			sky = (j.sky as Dictionary).duplicate()
		if j is Dictionary and j.get("pieces") is Array:
			var ok: Array = []
			for p in j.pieces:
				if PIECES.has(str(p)):
					ok.append(str(p))
			if not ok.is_empty() and ok.size() == (j.pieces as Array).size():
				pieces = ok
				if j.get("h") is Array:
					mods_h = (j.h as Array).duplicate()
				if j.get("t") is Array:
					mods_t = (j.t as Array).duplicate()
					# Kurven: Neigung nur nach innen (ältere Stände konnten nach außen kippen)
					for k in mini(mods_t.size(), pieces.size()):
						var pc: Dictionary = PIECES[pieces[k]]
						if str(pc.kind) == "turn":
							var dd := int(pc.d)
							mods_t[k] = clampf(float(mods_t[k]) * dd, -float(pc.bank), MAX_BANK - float(pc.bank)) * dd
				if j.get("tun") is Array:
					mods_tun = (j.tun as Array).duplicate()
			elif not ok.is_empty():
				pieces = ok


# ================================================================== Welt und Musik

func _build_env() -> void:
	env_node = WorldEnvironment.new()
	env_node.environment = Environment.new()
	add_child(env_node)
	sun = DirectionalLight3D.new()
	add_child(sun)
	ground = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(9000, 9000)
	ground.mesh = pm
	ground.position = Vector3(0, DecoLib.GROUND_Y, 0)
	dress.add_child(ground)


func _apply_sky() -> void:
	sky = SkyLib.merged(sky)
	SkyLib.build(sky, env_node.environment, sun, ground)
	if TUBE:
		# tubeOut: nur die Strecke vor Schwarz, kein Himmel, kein Boden, keine Deko
		var e: Environment = env_node.environment
		e.sky = null
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0, 0, 0)
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.55, 0.6, 0.7)
		e.fog_enabled = false
		if ground != null:
			ground.visible = false
		if deco_root != null:
			deco_root.visible = false


# Stützen unter angehobener Fahrbahn und Deko an ihren Platz
func _rebuild_dress() -> void:
	var L := track.get_length()
	var xs: Array = []
	var o := 10.0
	while o < L:
		var f := track.frame_at(o)
		if f.origin.y > 2.5:
			xs.append(f.origin)
		o += 22.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var cm := CylinderMesh.new()
	cm.top_radius = 1.1
	cm.bottom_radius = 1.5
	cm.height = 1.0
	cm.radial_segments = 12
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.32, 0.33, 0.36)
	pmat.metallic = 0.5
	pmat.roughness = 0.5
	cm.material = pmat
	mm.mesh = cm
	mm.instance_count = xs.size()
	for k in xs.size():
		var top: Vector3 = xs[k]
		var hgt := top.y - 0.6 - DecoLib.GROUND_Y
		mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3(1, hgt, 1)), Vector3(top.x, DecoLib.GROUND_Y + hgt * 0.5, top.z)))
	pillars.multimesh = mm
	_rebuild_tunnels()
	_rebuild_decos()


func _rebuild_tunnels() -> void:
	if tunnel_root == null:
		tunnel_root = Node3D.new()
		dress.add_child(tunnel_root)
	for c in tunnel_root.get_children():
		c.queue_free()
	var L := track.get_length()
	if L <= 0.0:
		return
	var i := 0
	while i < pieces.size():
		if not _is_tunnel(i):
			i += 1
			continue
		var a := i
		var fl := _is_flat(i)
		var sty := _tstyle(i)
		while i + 1 < pieces.size() and _is_tunnel(i + 1) and _tstyle(i + 1) == sty:
			i += 1
		var b := i
		var g1: Dictionary = geo[b]
		var o0 := track.closest_offset(geo[a].E)
		var o1 := track.closest_offset(g1.segs[g1.segs.size() - 1].pos)
		if o1 < o0 + 1.0 and closed:
			if o1 < 1.0:
				o1 = L
			else:
				tunnel_root.add_child(_tunnel_mesh(o0, L, true, false, fl, sty))
				o0 = 0.0
				tunnel_root.add_child(_tunnel_mesh(o0, o1, false, true, fl, sty))
				i += 1
				continue
		tunnel_root.add_child(_tunnel_mesh(o0, o1, true, true, fl, sty))
		i += 1
	_rebuild_water()
	_start_mark()


# Start deutlich zeigen (John): grünes Leuchttor über der Fahrbahn, Schild „START“ (auch in der Übersicht lesbar)
# und ein Pfeil in Fahrtrichtung auf der Fahrbahn
func _start_mark() -> void:
	if track.get_length() <= 1.0:
		return
	var f := track.frame_at(0.0)
	var W := track.width_at(0.0) * 0.5 + 0.6
	var root := Node3D.new()
	tunnel_root.add_child(root)
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(0.3, 1.0, 0.45)
	var H := 5.5
	for b in [[Vector3(-W, H * 0.5, 0), Vector3(0.5, H, 0.5)], [Vector3(W, H * 0.5, 0), Vector3(0.5, H, 0.5)], [Vector3(0, H, 0), Vector3(W * 2.0 + 0.5, 0.5, 0.5)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[1]
		mi.mesh = bm
		mi.material_override = gm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.transform = Transform3D(f.basis, f * (b[0] as Vector3))
		root.add_child(mi)
	# Pfeil auf der Fahrbahn, zeigt in Fahrtrichtung (Strecke läuft hier nach −z im Rahmen)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fw := -1.0
	var L := W * 2.2
	var pts := [Vector3(0, 0.12, fw * (L + 1.0)), Vector3(-W * 0.8, 0.12, fw * 1.0), Vector3(W * 0.8, 0.12, fw * 1.0)]
	for p in pts:
		st.set_normal(Vector3.UP)
		st.add_vertex(f * (p as Vector3))
	var am := MeshInstance3D.new()
	am.mesh = st.commit()
	var am2 := gm.duplicate() as StandardMaterial3D
	am2.cull_mode = BaseMaterial3D.CULL_DISABLED
	am.material_override = am2
	root.add_child(am)
	var lb := Label3D.new()
	lb.text = "START"
	lb.font_size = 96
	lb.outline_size = 24
	lb.pixel_size = 0.1
	lb.modulate = Color(0.4, 1.0, 0.5)
	lb.outline_modulate = Color(0, 0.15, 0.05)
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.fixed_size = false
	lb.position = f * Vector3(0, H + 3.0, 0)
	root.add_child(lb)


# Wasser-Teile im Baukasten: blaue Seefläche über der Fahrbahn (im Rennen fehlt dort die Fahrbahn, man gleitet übers Wasser)
func _rebuild_water() -> void:
	for i in pieces.size():
		if not bool(PIECES[pieces[i]].get("water", false)):
			continue
		var g: Dictionary = geo[i]
		var o0 := track.closest_offset(g.E)
		var o1 := track.closest_offset(g.segs[g.segs.size() - 1].pos)
		if o1 < o0:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var steps := maxi(1, ceili((o1 - o0) / 2.0))
		var pv: Array = []
		for kk in steps + 1:
			var o := lerpf(o0, o1, float(kk) / steps)
			var f := track.frame_at(o)
			var W := track.width_at(o) * 0.5 + 9.0
			var row := [f * Vector3(-W, 0.08, 0.0), f * Vector3(W, 0.08, 0.0)]
			if not pv.is_empty():
				for v in [pv[0], row[0], row[1], pv[0], row[1], pv[1]]:
					st.set_normal(Vector3.UP)
					st.add_vertex(v)
			pv = row
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.05, 0.35, 0.6, 0.85)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.metallic = 0.2
		m.roughness = 0.1
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tunnel_root.add_child(mi)


# Tunnelröhre über der Fahrbahn: Gewölbe, Leuchtbänder an der Decke, Portale an den Enden
# Querschnitt: Gewölbe (th 0…π) bzw. beim Flachtunnel ein breites, niedriges Rechteck – Punkt und Normale nach innen
func _tprof(th: float, R: float, flat: bool) -> Array:
	if not flat:
		return [Vector3(cos(th) * R, 0.2 + sin(th) * R * 0.78, 0.0), -Vector3(cos(th), sin(th) * 0.78, 0.0).normalized()]
	var H := R * 0.32
	var P := 2.0 * H + 2.0 * R
	var s := th / PI * P
	if s < H:
		return [Vector3(R, s, 0.0), Vector3(-1, 0, 0)]
	if s < H + 2.0 * R:
		return [Vector3(R - (s - H), H, 0.0), Vector3(0, -1, 0)]
	return [Vector3(-R, H - (s - H - 2.0 * R), 0.0), Vector3(1, 0, 0)]


func _tunnel_mesh(o0: float, o1: float, portal0: bool, portal1: bool, flat := false, sty := 0) -> Node3D:
	var dark := sty == 2
	var root := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lt := SurfaceTool.new()
	lt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var N := 14
	var steps := maxi(1, ceili((o1 - o0) / 2.0))
	var prev: Array = []
	var prevl: Array = []
	for k in steps + 1:
		var o := lerpf(o0, o1, float(k) / steps)
		var f := track.frame_at(o)
		var R := track.width_at(o) * 0.5 + (2.2 if flat else 1.3)
		var ring: Array = []
		for j in N + 1:
			var th := PI * float(j) / N
			var pr: Array = _tprof(th, R, flat)
			ring.append([f * (pr[0] as Vector3), f.basis * (pr[1] as Vector3), float(j) / N, o / 8.0])
		# Außenhaut (etwas größer, Normalen nach außen) – damit die Röhre von außen nicht schwarz wirkt
		for j in N + 1:
			var th := PI * float(j) / N
			var pr: Array = _tprof(th, R + 0.6, flat)
			ring.append([f * (pr[0] as Vector3), f.basis * -(pr[1] as Vector3), float(j) / N, o / 8.0])
		var lring: Array = []
		if flat:
			# Flachtunnel: zwei Leuchtbänder längs unter der Decke (im Rennen kommen dazu die Querleisten)
			for sx in [-0.45, 0.45]:
				var c := Vector3(sx * R, R * 0.32 - 0.05, 0.0)
				lring.append([f * (c - Vector3(0.3, 0, 0)), f * (c + Vector3(0.3, 0, 0))])
		else:
			for th in [PI * 0.33, PI * 0.67]:
				var c := Vector3(cos(th) * R * 0.97, 0.2 + sin(th) * R * 0.78 * 0.97, 0.0)
				var tg := Vector3(-sin(th), cos(th), 0.0) * 0.35
				lring.append([f * (c - tg), f * (c + tg)])
		if not prev.is_empty():
			for j in N * 2 + 1:
				if j == N:
					continue
				var q := [prev[j], prev[j + 1], ring[j + 1], ring[j]]
				for t0 in [[0, 1, 2], [0, 2, 3]]:
					var t: Array = t0
					# Vorderseite (Godot: im Uhrzeigersinn) muss zur Normale zeigen
					var fa: Vector3 = q[t[0]][0]
					var fnrm: Vector3 = ((q[t[2]][0] as Vector3) - fa).cross((q[t[1]][0] as Vector3) - fa)
					if fnrm.dot(q[t[0]][1]) < 0.0:
						t = [t[0], t[2], t[1]]
					for vi in t:
						st.set_normal(q[vi][1])
						st.set_uv(Vector2(q[vi][2], q[vi][3]))
						st.add_vertex(q[vi][0])
			for m in 2:
				var a0: Vector3 = prevl[m][0]
				var a1: Vector3 = prevl[m][1]
				var b0: Vector3 = lring[m][0]
				var b1: Vector3 = lring[m][1]
				for v in [a0, a1, b1, a0, b1, b0]:
					lt.add_vertex(v)
		prev = ring
		prevl = lring
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.21, 0.24)
	m.metallic = 0.3
	m.roughness = 0.6
	if ResourceLoader.exists("res://tex/rail_cr.png"):
		m.albedo_texture = load("res://tex/rail_cr.png")
		m.albedo_color = Color(0.45, 0.46, 0.5)
	if dark:
		m.albedo_texture = null
		m.albedo_color = Color(0.015, 0.015, 0.02)
		m.metallic = 0.0
		m.roughness = 1.0
	# Vorschau der neuen Tunnelarten (tubeOut): Grundfarbe der Röhre und Farbe der Lichtleiste
	var tcol := {3: [Color(0.85, 0.86, 0.88), Color(0.1, 0.1, 0.12)], 4: [Color(0.03, 0.05, 0.07), Color(0.2, 1.0, 0.9)],
		5: [Color(0.35, 0.33, 0.28), Color(1.0, 0.7, 0.1)], 6: [Color(0.12, 0.07, 0.03), Color(1.0, 0.55, 0.15)],
		7: [Color(0.02, 0.01, 0.04), Color(0.75, 0.3, 1.0)], 8: [Color(0.01, 0.04, 0.02), Color(0.3, 1.0, 0.5)],
		9: [Color(0.01, 0.01, 0.04), Color(0.55, 0.7, 1.0)], 10: [Color(0.01, 0.01, 0.01), Color(0.95, 0.95, 0.95)],
		11: [Color(0.02, 0.03, 0.05), Color(0.2, 0.9, 1.0)], 12: [Color(0.02, 0.01, 0.01), Color(1.0, 0.25, 0.3)],
		13: [Color(0.25, 0.03, 0.2), Color(1.0, 0.35, 0.85)], 14: [Color(0.01, 0.03, 0.04), Color(1.0, 0.75, 0.3)],
		15: [Color(0.01, 0.01, 0.01), Color(0.95, 0.95, 0.95)], 16: [Color(0.15, 0.2, 0.25), Color(0.6, 0.9, 1.0)],
		17: [Color(0.01, 0.02, 0.015), Color(0.3, 1.0, 0.6)], 18: [Color(0.04, 0.01, 0.02), Color(1.0, 0.45, 0.4)],
		19: [Color(0.01, 0.015, 0.05), Color(0.4, 0.6, 1.0)], 20: [Color(0.01, 0.03, 0.015), Color(0.3, 1.0, 0.5)],
		21: [Color(0.01, 0.02, 0.03), Color(0.2, 0.9, 1.0)], 22: [Color(0.02, 0.01, 0.04), Color(0.6, 0.45, 1.0)],
		23: [Color(0.03, 0.005, 0.01), Color(1.0, 0.25, 0.4)], 24: [Color(0.005, 0.01, 0.015), Color(0.4, 0.9, 1.0)],
		25: [Color(0.01, 0.03, 0.015), Color(0.3, 1.0, 0.5)], 26: [Color(0.04, 0.03, 0.005), Color(1.0, 0.8, 0.25)],
		27: [Color(0.02, 0.01, 0.04), Color(0.75, 0.45, 1.0)], 28: [Color(0.04, 0.01, 0.01), Color(1.0, 0.35, 0.3)],
		29: [Color(0.7, 0.85, 1.0), Color(1.0, 0.9, 0.55)], 30: [Color(0.03, 0.0, 0.0), Color(1.0, 0.15, 0.05)],
		31: [Color(0.9, 0.5, 0.7), Color(1.0, 0.85, 0.3)], 32: [Color(0.02, 0.015, 0.02), Color(1.0, 0.8, 0.35)],
		33: [Color(0.03, 0.03, 0.03), Color(1.0, 0.4, 0.1)],
		34: [Color(0.05, 0.15, 0.95), Color(1.0, 0.85, 0.1)], 35: [Color(0.02, 0.0, 0.03), Color(1.0, 0.2, 0.8)],
		36: [Color(0.0, 0.0, 0.0), Color(1.0, 0.0, 0.0)],
		37: [Color(0.03, 0.04, 0.05), Color(0.15, 0.85, 1.0)], 38: [Color(0.01, 0.01, 0.01), Color(1.0, 0.1, 0.12)],
		39: [Color(0.03, 0.03, 0.03), Color(1.0, 0.55, 0.2)],
		40: [Color(0.02, 0.03, 0.05), Color(0.3, 0.9, 1.0)],
		41: [Color(0.0, 0.0, 0.0), Color(1.0, 1.0, 1.0)]}
	if tcol.has(sty):
		m.albedo_texture = null
		m.albedo_color = tcol[sty][0]
	mi.material_override = m
	root.add_child(mi)
	var li := MeshInstance3D.new()
	li.mesh = lt.commit()
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	lm.albedo_color = (Color(1.0, 0.3, 0.8) if dark else (tcol[sty][1] if tcol.has(sty) else Color(0.5, 0.95, 1.0))) * 1.5
	li.material_override = lm
	li.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(li)
	for pe in [[portal0, o0], [portal1, o1]]:
		if not pe[0] or flat:
			continue
		var f := track.frame_at(pe[1])
		var R := track.width_at(pe[1]) * 0.5 + 1.3
		var por := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = R
		tm.outer_radius = R + 1.6
		tm.rings = 32
		tm.ring_segments = 6
		por.mesh = tm
		var pm := StandardMaterial3D.new()
		pm.albedo_color = Color(0.3, 0.31, 0.35)
		pm.metallic = 0.5
		pm.roughness = 0.45
		por.material_override = pm
		# Ring steht senkrecht zur Fahrtrichtung, halb in der Erde (nur der obere Bogen ist zu sehen)
		por.transform = Transform3D(Basis(f.basis.x, -f.basis.z, f.basis.y) * Basis().scaled(Vector3(1, 1, 0.78)), f.origin + f.basis.y * 0.2)
		root.add_child(por)
	return root


func _rebuild_decos() -> void:
	# vorhandene Modelle wiederverwenden (nur verschieben) – neu gebaut wird nur, was sich wirklich geändert hat
	var old: Array = []
	for c in deco_root.get_children():
		if not c.is_queued_for_deletion():
			old.append(c)
	var used := 0
	for k in decos.size():
		var e: Dictionary = decos[k]
		if not DecoLib.CAT.has(str(e.get("id", ""))):
			continue
		if str(e.get("mode", "")) == "track":
			e.off = clampf(float(e.off), 0.0, maxf(0.0, track.get_length() - 0.1))
		var w := track.width_at(float(e.get("off", 0.0)))
		var n: Node3D = null
		if used < old.size():
			var c: Node3D = old[used]
			if str(c.get_meta("deco_id", "")) == str(e.id) and absf(float(c.get_meta("deco_w", 0.0)) - w) < 0.5:
				n = c
			else:
				c.queue_free()
		if n == null:
			n = DecoLib.make(e.id, w)
			n.set_meta("deco_id", str(e.id))
			n.set_meta("deco_w", w)
			deco_root.add_child(n)
			if used < old.size():
				deco_root.move_child(n, old[used].get_index())
		used += 1
		n.transform = DecoLib.resolve(track, e)
		n.set_meta("deco_index", k)
	for i in range(used, old.size()):
		old[i].queue_free()
	_update_sel_ring()
	_tube_marks()


func _update_sel_ring() -> void:
	var im := ImmediateMesh.new()
	if deco_sel >= 0 and deco_sel < decos.size():
		var e: Dictionary = decos[deco_sel]
		var xf := DecoLib.resolve(track, e)
		var rr := float(DecoLib.CAT[e.id].r) * float(e.get("sc", 1.0)) + 2.0
		im.surface_begin(Mesh.PRIMITIVE_LINES)
		for k in 48:
			for kk in [k, k + 1]:
				var a: float = TAU * kk / 48.0
				im.surface_add_vertex(xf.origin + Vector3(cos(a) * rr, 0.6, sin(a) * rr))
		im.surface_end()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.6, 0.2)
		m.no_depth_test = true
		im.surface_set_material(0, m)
	sel_ring.mesh = im


func _build_grid() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(16000, 16000)
	mi.mesh = pm
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform float cell = 40.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 q = (wp.xz + cell * 0.5) / cell;
	vec2 g = abs(fract(q) - 0.5);
	float w = fwidth(q.x) * 1.2;
	float l = smoothstep(0.5 - w, 0.5, max(g.x, g.y));
	vec2 q5 = (wp.xz + cell * 0.5) / (cell * 5.0);
	vec2 g5 = abs(fract(q5) - 0.5);
	float l5 = smoothstep(0.5 - fwidth(q5.x) * 1.5, 0.5, max(g5.x, g5.y));
	ALBEDO = vec3(0.1, 0.35, 0.45) * l * 0.6 + vec3(0.2, 0.55, 0.65) * l5 * 0.6;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	mi.material_override = m
	mi.position = Vector3(0, DecoLib.GROUND_Y + 0.05, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)


func _play_music() -> void:
	music = AudioStreamPlayer.new()
	if AudioServer.get_bus_index("Music") >= 0:
		music.bus = "Music"
	var cfg := ConfigFile.new()
	var st: AudioStream
	if cfg.load("user://settings.cfg") == OK:
		var ext := str(cfg.get_value("s", "osong", ""))
		if ext != "" and FileAccess.file_exists("user://own_song." + ext):
			var b := FileAccess.get_file_as_bytes("user://own_song." + ext)
			if ext == "ogg":
				st = AudioStreamOggVorbis.load_from_buffer(b)
			elif ext == "wav":
				st = AudioStreamWAV.load_from_buffer(b)
			else:
				var m3 := AudioStreamMP3.new()
				m3.data = b
				st = m3
		music.volume_db = linear_to_db(maxf(0.001, float(cfg.get_value("s", "music", 0.6)))) - 4.0
	if st == null and ResourceLoader.exists("res://sfx/music_menu.ogg"):
		st = load("res://sfx/music_menu.ogg")
	if st == null:
		return
	if st is AudioStreamMP3:
		(st as AudioStreamMP3).loop = true
	elif st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	music.stream = st
	add_child(music)
	music.play()


# ================================================================== Streckenliste
# Jede Strecke hat einen eigenen Ordner user://builder/tracks/<id>/ (strecke.json = Bauplan, strecke.tres = Kurve).
# Die Rennversion der gerade gewählten Strecke liegt immer unter user://builder/rennen.dat (die liest das Spiel).
# Später passen hier Teilen (Ordner als Datei), Bestzeiten je Strecke und ein Vorschaubild dazu, ohne Umbau.

var cur_id := "s1"
var tlist: Array = []          # [{"id", "name"}]
var list_panel: Control = null
var _del_armed := 0.0


func _tdir(id: String = "") -> String:
	return SAVE_DIR + "/tracks/" + (cur_id if id == "" else id) + "/"


func _save_file() -> String:
	return _tdir() + "strecke.json"


func _cur_name() -> String:
	for t in tlist:
		if str(t.id) == cur_id:
			return str(t.name)
	return "Strecke"


func _index_load() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR + "/tracks")
	if FileAccess.file_exists(INDEX_FILE):
		var j = JSON.parse_string(FileAccess.get_file_as_string(INDEX_FILE))
		if j is Dictionary and j.get("list") is Array and not (j.list as Array).is_empty():
			tlist = (j.list as Array).duplicate(true)
			cur_id = str(j.get("cur", tlist[0].id))
			return
	# erster Start mit Streckenliste: bisherige Strecke wird „Strecke 1“ (nichts geht verloren)
	tlist = [{"id": "s1", "name": "Strecke 1"}]
	cur_id = "s1"
	DirAccess.make_dir_recursive_absolute(_tdir())
	if FileAccess.file_exists(OLD_SAVE):
		DirAccess.copy_absolute(OLD_SAVE, _save_file())
	_index_save()


func _index_save() -> void:
	var f := FileAccess.open(INDEX_FILE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"cur": cur_id, "list": tlist}))
		f.close()


func _switch_to(id: String) -> void:
	if id == cur_id:
		_close_list()
		return
	_flush_save()
	_save_now()
	cur_id = id
	_index_save()
	_reload_track()
	_close_list()
	_say("„%s“ geöffnet" % _cur_name())


func _reload_track() -> void:
	_load()
	undo_stack.clear()
	redo_stack.clear()
	cursor = -1
	sel_a = -1
	deco_sel = -1
	placing = ""
	_apply_sky()
	_fill_deco_palette()
	_sync_sliders()
	_rebuild()
	_fit_view()
	_save()


func _new_id() -> String:
	var n := 1
	while true:
		var ok := true
		for t in tlist:
			if str(t.id) == "s%d" % n:
				ok = false
		if ok:
			return "s%d" % n
		n += 1
	return "s1"


func _list_new() -> void:
	_flush_save()
	_save_now()
	var id := _new_id()
	tlist.append({"id": id, "name": "Strecke %d" % (tlist.size() + 1)})
	cur_id = id
	DirAccess.make_dir_recursive_absolute(_tdir())
	var f := FileAccess.open(_save_file(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"v": 3, "pieces": ["ziel"], "h": [0.0], "t": [0.0], "tun": [false],
			"decos": [{"id": "zielbogen", "mode": "track", "off": 6.0, "rot": 0.0, "sc": 1.0}], "sky": {}, "start": 0}))
		f.close()
	_index_save()
	_reload_track()
	_close_list()
	_say("Neue Strecke – tippe unten auf Teile oder zieh sie an den grünen Pfeil")


func _list_copy() -> void:
	_flush_save()
	_save_now()
	var src := _save_file()
	var name := _cur_name() + " (Kopie)"
	var id := _new_id()
	DirAccess.make_dir_recursive_absolute(_tdir(id))
	DirAccess.copy_absolute(src, _tdir(id) + "strecke.json")
	tlist.append({"id": id, "name": name})
	cur_id = id
	_index_save()
	_reload_track()
	_close_list()
	_say("Kopie angelegt: „%s“" % name)


func _list_delete() -> void:
	_flush_save()
	if tlist.size() <= 1:
		_say("Die letzte Strecke bleibt – leg erst eine neue an")
		return
	if Time.get_ticks_msec() / 1000.0 - _del_armed > 3.0:
		_del_armed = Time.get_ticks_msec() / 1000.0
		_say("Nochmal „Löschen“ tippen, um „%s“ wirklich zu löschen" % _cur_name())
		return
	_del_armed = 0.0
	var gone := _cur_name()
	var d := _tdir()
	for fn in ["strecke.json", "strecke.tres"]:
		if FileAccess.file_exists(d + fn):
			DirAccess.remove_absolute(d + fn)
	DirAccess.remove_absolute(d.trim_suffix("/"))
	for i in tlist.size():
		if str(tlist[i].id) == cur_id:
			tlist.remove_at(i)
			break
	cur_id = str(tlist[0].id)
	_index_save()
	_reload_track()
	_close_list()
	_say("„%s“ gelöscht" % gone)


func _list_rename(nm: String) -> void:
	nm = nm.strip_edges()
	if nm == "":
		return
	for t in tlist:
		if str(t.id) == cur_id:
			t.name = nm.left(28)
	_index_save()
	_update_status()
	_open_list()   # Liste neu zeichnen


func _close_list() -> void:
	if list_panel != null and is_instance_valid(list_panel):
		list_panel.queue_free()
	list_panel = null


# Vollbild-Fenster mit dunklem Hintergrund (für Streckenliste und Werkzeuge)
func _popup(title: String) -> VBoxContainer:
	_close_list()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(root)
	list_panel = root
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
			_close_list())
	root.add_child(dim)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _style(Color(0.04, 0.05, 0.08, 0.97), Color(1, 0.62, 0.38, 0.8), 26))
	pc.set_anchors_preset(Control.PRESET_FULL_RECT)
	pc.offset_left = 30
	pc.offset_right = -30
	pc.offset_top = 170
	pc.offset_bottom = -170
	root.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pc.add_child(v)
	var hl := Label.new()
	hl.text = title
	hl.add_theme_font_size_override("font_size", 32)
	hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hl.modulate = Color(1, 0.75, 0.55)
	v.add_child(hl)
	return v


func _open_list() -> void:
	var v := _popup("Meine Strecken")
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 8)
	sc.add_child(lv)
	for t in tlist:
		var id := str(t.id)
		var b := _btn(("▶  " if id == cur_id else "") + str(t.name), id == cur_id)
		b.add_theme_font_size_override("font_size", 28)
		b.custom_minimum_size.y = 76
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func() -> void: _switch_to(id))
		lv.add_child(b)
	var rn := HBoxContainer.new()
	rn.add_theme_constant_override("separation", 8)
	v.add_child(rn)
	var le := LineEdit.new()
	le.text = _cur_name()
	le.placeholder_text = "Name der Strecke"
	le.add_theme_font_size_override("font_size", 26)
	le.custom_minimum_size.y = 66
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.text_submitted.connect(func(tx: String) -> void: _list_rename(tx))
	rn.add_child(le)
	var bok := _btn("✎ Umbenennen")
	bok.add_theme_font_size_override("font_size", 22)
	bok.custom_minimum_size.y = 66
	bok.pressed.connect(func() -> void: _list_rename(le.text))
	rn.add_child(bok)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	for d in [["＋ Neu", _list_new], ["⧉ Kopieren", _list_copy], ["✕ Löschen", _list_delete], ["Schließen", _close_list]]:
		var b2 := _btn(d[0])
		b2.add_theme_font_size_override("font_size", 22)
		b2.custom_minimum_size.y = 66
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b2.pressed.connect(d[1])
		row.add_child(b2)


# ================================================================== Werkzeuge
# Jedes Werkzeug arbeitet auf der Teileliste, prüft mit _chain (ohne Neuaufbau), ob der Rundkurs zu bleibt und nichts
# kollidiert, und übernimmt nur dann. Deko auf der Strecke wandert mit ihrem Teil mit. Alles mit „Zurück“ umkehrbar.
# Später passen hier z. B. „Hügel einstreuen“, „Spiegeln“ oder „Zufallsstrecke“ dazu.

func _open_tools() -> void:
	var v := _popup("Werkzeuge")
	var defs := [
		["Alle Bögen → Steilkurven", func() -> void: _tool_swap_all({"bogen_l": "steil_l", "bogen_r": "steil_r"}, "Steilkurven")],
		["Alle Steilkurven → Bögen", func() -> void: _tool_swap_all({"steil_l": "bogen_l", "steil_r": "bogen_r"}, "Bögen")],
		["Enge Kurven → weite Bögen", _tool_widen],
		["Alle Kurven eine Stufe weiter (auch Steilkurven)", func() -> void: _tool_widen({"kurve_l": "bogen_l", "kurve_r": "bogen_r", "bogen_l": "weit_l", "bogen_r": "weit_r", "steil_l": "steilweit_l", "steil_r": "steilweit_r"})],
		["Strecke verlängern", _tool_longer],
		["Strecke verkürzen", _tool_shorter],
		[("Markierte Teile glätten (%d)" % _sel_indices().size()) if _sel_indices().size() >= 2 else "Höhen glätten (ganze Strecke)", _tool_smooth],
		["Höhe am Ende ausgleichen", _tool_level]]
	for d in defs:
		var b := _btn(d[0], d[0] != "Schließen")
		b.add_theme_font_size_override("font_size", 26)
		b.custom_minimum_size.y = 80
		b.pressed.connect(d[1])
		v.add_child(b)
	_tool_slider(v, "r_width", "Fahrbahnbreite", func(x: float) -> String: return "%d %%" % int(round(lerpf(70.0, 150.0, x))), true, 2.25 if TUBE else 1.0)   # tubeOut: bis 250 % (John)
	_tool_slider(v, "r_size", "Größe im Rennen", func(x: float) -> String: return ("×%.1f" % lerpf(0.8, 2.0, x)).replace(".", ",") + " (links kompakt und kurvig, rechts weit)", false)
	# Rundenzahl im Rennen (John): Auto = nach Streckenlänge (ein Rennen dauert etwa gleich lang)
	var rl := Label.new()
	rl.text = "Runden im Rennen"
	rl.add_theme_font_size_override("font_size", 22)
	v.add_child(rl)
	var rrow := HBoxContainer.new()
	rrow.add_theme_constant_override("separation", 6)
	v.add_child(rrow)
	var lap_btns: Array = []
	var paint := func() -> void:
		var cur := int(sky.get("laps", 0))
		for lb2 in lap_btns:
			var on: bool = int((lb2 as Button).get_meta("n")) == cur
			var st2 := _style(Color(0.93, 0.41, 0.18) if on else Color(0.05, 0.06, 0.1, 0.82), Color(1, 0.7, 0.54) if on else Color(1, 1, 1, 0.25))
			for nm in ["normal", "hover", "focus", "pressed"]:
				(lb2 as Button).add_theme_stylebox_override(nm, st2)
	for nl in [0, 2, 3, 4, 5, 7, 10]:
		var lb3 := _btn("Auto" if nl == 0 else str(nl))
		lb3.add_theme_font_size_override("font_size", 24)
		lb3.custom_minimum_size.y = 64
		lb3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb3.set_meta("n", nl)
		lb3.pressed.connect(func() -> void:
			if int(sky.get("laps", 0)) == nl:
				return
			_push_undo()
			sky["laps"] = nl
			_save()
			paint.call()
			_say("Runden: %s" % ("automatisch nach Streckenlänge" if nl == 0 else str(nl))))
		rrow.add_child(lb3)
		lap_btns.append(lb3)
	paint.call()
	var hint := Label.new()
	hint.text = "Der Rundkurs bleibt immer geschlossen · „Zurück“ macht jedes Werkzeug rückgängig"
	hint.add_theme_font_size_override("font_size", 18)
	hint.modulate = Color(1, 1, 1, 0.6)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	var bc := _btn("Schließen")
	bc.add_theme_font_size_override("font_size", 26)
	bc.custom_minimum_size.y = 72
	bc.pressed.connect(_close_list)
	v.add_child(bc)


func _wf() -> float:
	return lerpf(0.7, 1.5, float(SkyLib.merged(sky).get("r_width", 0.375)))


# Regler wie in der Fahrphysik (John): ziehen nur am Knopf; ein Tipp daneben rückt nur ein kleines Stück in die
# Richtung, statt den Wert dorthin springen zu lassen. Jeder Griff merkt sich den Stand für „Zurück“.
func _safe_slider(sl: HSlider) -> void:
	sl.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var r := (sl.value - sl.min_value) / maxf(1e-6, sl.max_value - sl.min_value)
			var gx := 12.0 + r * (sl.size.x - 24.0)
			_push_undo()
			redo_stack.clear()
			if absf((ev as InputEventMouseButton).position.x - gx) > 44.0:
				sl.accept_event()
				var stp := (sl.max_value - sl.min_value) * 0.04
				sl.value = clampf(sl.value + signf((ev as InputEventMouseButton).position.x - gx) * stp, sl.min_value, sl.max_value)
				_save())


func _tool_slider(v: VBoxContainer, key: String, title: String, fmt: Callable, live: bool, maxv := 1.0) -> void:
	var lb := Label.new()
	lb.add_theme_font_size_override("font_size", 22)
	v.add_child(lb)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = maxv
	sl.step = 0.005
	sl.custom_minimum_size = Vector2(0, 52)
	sl.value = float(SkyLib.merged(sky).get(key, 0.5))
	lb.text = title + ": " + str(fmt.call(sl.value))
	# Beim Ziehen nicht bei jedem Schritt neu bauen (ruckelte heftig, John): höchstens alle 0,25 s eine Vorschau,
	# der Rest der Werkzeugliste wird solange durchsichtig, damit man die Strecke dahinter sieht
	var tm := Timer.new()
	tm.one_shot = true
	tm.wait_time = 0.25
	tm.timeout.connect(_rebuild)
	v.add_child(tm)
	sl.value_changed.connect(func(x: float) -> void:
		sky[key] = x
		lb.text = title + ": " + str(fmt.call(x))
		if live and tm.is_stopped():
			tm.start())
	sl.drag_started.connect(func() -> void:
		_popup_see_through(v, [lb, sl], true))
	_safe_slider(sl)
	sl.drag_ended.connect(func(_c: bool) -> void:
		tm.stop()
		_popup_see_through(v, [lb, sl], false)
		_rebuild()
		_save())
	v.add_child(sl)


# Werkzeugliste beim Ziehen eines Reglers ausblenden – nur Regler und seine Beschriftung bleiben sichtbar
func _popup_see_through(v: VBoxContainer, keep: Array, on: bool) -> void:
	if not is_instance_valid(list_panel):
		return
	var dim := list_panel.get_child(0) as ColorRect
	var pc := list_panel.get_child(1) as Control
	if dim:
		dim.color.a = 0.0 if on else 0.6
	if pc:
		pc.self_modulate.a = 0.15 if on else 1.0
	for c in v.get_children():
		if c is CanvasItem and not keep.has(c):
			(c as CanvasItem).modulate.a = 0.0 if on else 1.0


func _chain_ok(list: Array, mh: Array, mt: Array, need_closed: bool) -> bool:
	var ch := _chain(list, mh, mt)
	return ch.bad.is_empty() and (ch.closed or not need_closed)


# Deko auf der Strecke merkt sich ihr Teil und die Stelle darin (0…1), damit sie nach dem Umbau mitwandert
func _deco_anchor() -> Array:
	var rng := _piece_ranges()
	var L := track.get_length()
	var out: Array = []
	for e in decos:
		if str(e.get("mode", "abs")) != "track":
			out.append(null)
			continue
		var o := float(e.get("off", 0.0))
		var hit = null
		for i in rng.size():
			var a: float = rng[i][0]
			var b: float = rng[i][1]
			var ln := fposmod(b - a, L) if L > 0.0 else 0.0
			var d := fposmod(o - a, L) if L > 0.0 else 0.0
			if ln > 0.1 and d <= ln:
				hit = [i, d / ln]
				break
		out.append(hit)
	return out


func _piece_ranges() -> Array:
	var r: Array = []
	for g in geo:
		var segs: Array = g.segs
		r.append([track.closest_offset(segs[0].pos), track.closest_offset(g.E)])
	return r


func _deco_reanchor(anch: Array, old_to_new: Array) -> void:
	var rng := _piece_ranges()
	var L := track.get_length()
	for k in decos.size():
		var a = anch[k] if k < anch.size() else null
		if a == null:
			continue
		var ni: int = old_to_new[int(a[0])] if int(a[0]) < old_to_new.size() else -1
		if ni < 0 or ni >= rng.size():
			continue
		var o0: float = rng[ni][0]
		var ln := fposmod(float(rng[ni][1]) - o0, L)
		decos[k].off = fposmod(o0 + ln * float(a[1]), L)


# Teileliste übernehmen (nach erfolgreicher Prüfung): mods mitführen, Deko mitnehmen, neu aufbauen
func _tool_commit(list: Array, mh: Array, mt: Array, mtun: Array, old_to_new: Array, new_start: int) -> void:
	var anch := _deco_anchor()
	_push_undo()
	pieces = list
	mods_h = mh
	mods_t = mt
	mods_tun = mtun
	start_piece = new_start
	cursor = -1
	sel_a = -1
	_rebuild()
	_deco_reanchor(anch, old_to_new)
	_rebuild()
	_save()


func _tool_swap_all(m: Dictionary, what: String) -> void:
	var list := pieces.duplicate()
	var n := 0
	for i in list.size():
		if m.has(list[i]):
			list[i] = m[list[i]]
			n += 1
	if n == 0:
		_say("Keine passenden Kurven in der Strecke")
		return
	_sync_mods()
	var idx: Array = range(pieces.size())
	_tool_commit(list, mods_h.duplicate(), mods_t.duplicate(), mods_tun.duplicate(), idx, start_piece)
	_close_list()
	_say("%d Kurven sind jetzt %s" % [n, what])


# enge Kurven → weite Bögen: erst alle auf einmal, sonst paarweise, solange der Rundkurs zu bleibt
func _tool_widen(mp: Dictionary = {"kurve_l": "bogen_l", "kurve_r": "bogen_r"}) -> void:
	_sync_mods()
	var list := pieces.duplicate()
	var all := list.duplicate()
	var ks: Array = []
	for i in list.size():
		if mp.has(list[i]):
			ks.append(i)
			all[i] = mp[all[i]]
	if ks.is_empty():
		_say("Keine engen Kurven in der Strecke")
		return
	var need := closed
	var n := 0
	if _chain_ok(all, mods_h, mods_t, need):
		list = all
		n = ks.size()
	else:
		var left := ks.duplicate()
		var progress := true
		while progress:
			progress = false
			for a in range(left.size()):
				for b in range(a + 1, left.size()):
					var tl := list.duplicate()
					tl[left[a]] = mp[tl[left[a]]]
					tl[left[b]] = mp[tl[left[b]]]
					if _chain_ok(tl, mods_h, mods_t, need):
						list = tl
						n += 2
						left.remove_at(b)
						left.remove_at(a)
						progress = true
						break
				if progress:
					break
	if n == 0:
		_say("Geht hier nicht, ohne dass der Rundkurs aufbricht – tausch einzelne Kurven von Hand")
		return
	var idx: Array = range(pieces.size())
	_tool_commit(list, mods_h.duplicate(), mods_t.duplicate(), mods_tun.duplicate(), idx, start_piece)
	_close_list()
	_say("%d von %d engen Kurven sind jetzt weite Bögen" % [n, ks.size()])


# verlängern: eine Gerade an zwei Stellen mit entgegengesetzter Fahrtrichtung einsetzen – so bleibt der Kurs zu
func _tool_longer() -> void:
	if not closed:
		_say("Verlängern geht nur bei einem geschlossenen Rundkurs")
		return
	_sync_mods()
	var cands: Array = []
	for i in range(1, geo.size()):
		for j in range(i + 1, geo.size()):
			if posmod(int(geo[i].next.h) - int(geo[j].next.h), 4) == 2:
				cands.append([i, j])
	cands.shuffle()
	for c in cands:
		var i: int = c[0]
		var j: int = c[1]
		var list := pieces.duplicate()
		var mh := mods_h.duplicate()
		var mt := mods_t.duplicate()
		var mtun := mods_tun.duplicate()
		for at in [j + 1, i + 1]:
			list.insert(at, "gerade")
			mh.insert(at, mh[at - 1])
			mt.insert(at, 0.0)
			mtun.insert(at, bool(mtun[at - 1]) and at < list.size() - 1 and bool(mtun[mini(at, mtun.size() - 1)]))
		if _chain_ok(list, mh, mt, true):
			var o2n: Array = []
			for k in pieces.size():
				o2n.append(k + (1 if k > i else 0) + (1 if k > j else 0))
			var ns := start_piece + (1 if start_piece > i else 0) + (1 if start_piece > j else 0)
			_tool_commit(list, mh, mt, mtun, o2n, ns)
			_close_list()
			_say("Zwei Geraden eingesetzt – Strecke ist jetzt %s lang" % _km())
			return
	_say("Hier passt keine Verlängerung rein, ohne dass sich Teile kreuzen")


# verkürzen: zwei Geraden mit entgegengesetzter Fahrtrichtung herausnehmen (oder zwei lange zu kurzen machen)
func _tool_shorter() -> void:
	if not closed:
		_say("Verkürzen geht nur bei einem geschlossenen Rundkurs")
		return
	_sync_mods()
	var st: Array = []
	for i in range(1, pieces.size()):
		if pieces[i] in ["gerade", "lang"] and not bool(mods_tun[i]):
			st.append(i)
	var cands: Array = []
	for a in st.size():
		for b in range(a + 1, st.size()):
			var i: int = st[a]
			var j: int = st[b]
			if posmod(int(geo[i].start.h) - int(geo[j].start.h), 4) == 2 and pieces[i] == pieces[j]:
				cands.append([i, j])
	cands.shuffle()
	for c in cands:
		var i: int = c[0]
		var j: int = c[1]
		var list := pieces.duplicate()
		var mh := mods_h.duplicate()
		var mt := mods_t.duplicate()
		var mtun := mods_tun.duplicate()
		var o2n: Array = []
		var ns := start_piece
		if pieces[i] == "lang":
			list[i] = "gerade"
			list[j] = "gerade"
			o2n = range(pieces.size())
		else:
			for at in [j, i]:
				list.remove_at(at)
				mh.remove_at(at)
				mt.remove_at(at)
				mtun.remove_at(at)
			for k in pieces.size():
				if k == i or k == j:
					o2n.append(maxi(0, k - 1 - (1 if k > i and k == j else 0)))
				else:
					o2n.append(k - (1 if k > i else 0) - (1 if k > j else 0))
			ns = start_piece - (1 if start_piece > i else 0) - (1 if start_piece > j else 0)
			if start_piece == i or start_piece == j:
				ns = 0
		if _chain_ok(list, mh, mt, true):
			_tool_commit(list, mh, mt, mtun, o2n, ns)
			_close_list()
			_say("Gekürzt – Strecke ist jetzt %s lang" % _km())
			return
	_say("Hier lässt sich nichts mehr kürzen, ohne die Form zu verändern")


func _km() -> String:
	return ("%.1f km" % (track.get_length() / 1000.0)).replace(".", ",")


# ▲ ▼ ⟲ ⟳ gedrückt halten: nach kurzer Pause wiederholt sich der Schritt, bis man loslässt
var _hold_timer: Timer = null
var _hold_act: Callable


var _grow_tap := 0
var _hold_fast := false
func select_all() -> void:
	if pieces.is_empty():
		return
	sel_a = 0
	cursor = pieces.size() - 1
	_update_highlights()
	_say("Alles markiert (%d Teile)" % pieces.size())


func _hold_start(act: Callable, fast := false) -> void:
	_hold_act = act
	_hold_fast = fast
	if _hold_timer == null:
		_hold_timer = Timer.new()
		_hold_timer.timeout.connect(func() -> void:
			# Sicherheit: kein Finger/Maus mehr unten oder nichts markiert → aufhören (sonst läuft es ewig weiter)
			var down := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)   # Touch erzeugt auf dem Handy auch Maus-Ereignisse
			if not down or cursor < 0:
				_hold_timer.stop()
				return
			# beschleunigen: bei der Markierung immer schneller (bis 30 ms), sonst gleichmäßig
			_hold_timer.wait_time = maxf(0.03, _hold_timer.wait_time * 0.8) if _hold_fast and _hold_timer.wait_time < 0.3 else (0.2 if _hold_fast else 0.11)
			if _hold_act.is_valid():
				_hold_act.call())
		add_child(_hold_timer)
	_hold_timer.wait_time = 0.45
	_hold_timer.start()


func _hold_stop() -> void:
	if _hold_timer != null:
		_hold_timer.stop()


# Markierung wandern lassen (◂ ▸): gleiche Länge, ein Teil weiter – praktisch bei hohen Brücken, die man schwer antippt
func move_sel(d: int) -> void:
	var n := pieces.size()
	if n < 2:
		return
	if cursor < 0:
		cursor = 1 if d > 0 else n - 1
		sel_a = cursor
	else:
		var span := cursor - sel_a
		var nc := cursor + d
		var na := sel_a + d
		if closed:
			if na < 0 or nc >= n:
				# am Ende rundherum weiter (Rundkurs)
				na = posmod(na, n)
				nc = na + span
				if nc >= n:
					nc = n - 1
					na = nc - span
		else:
			na = clampi(na, 0, n - 1 - span)
			nc = na + span
		sel_a = na
		cursor = nc
	_update_highlights()
	# Kamera folgt der Markierung
	var g: Dictionary = geo[cursor]
	var pz: Vector3 = g.segs[g.segs.size() / 2].pos
	cam_center = Vector3(pz.x, 0.0, pz.z)
	_say("%s markiert" % PIECES[pieces[cursor]].name)


# Höhen glätten: aus Sprüngen werden Rampen mit höchstens ~12 % Steigung. Hohe Stellen bleiben hoch, die Teile davor
# und dahinter werden angehoben (bzw. bei Senken abgesenkt), bis der Übergang sanft ist.
# Kuppe, Berg hoch/runter sind schon von sich aus Hügel – die kann das Glätten nicht wegnehmen, nur Tauschen
func _wave_hint(si: Array) -> String:
	for i in si:
		if str(pieces[int(i)]) in ["kuppe", "hoch", "runter"]:
			return " – Kuppe/Berg-Teile bleiben Hügel: zum Entfernen gegen Gerade tauschen"
	return ""


func _tool_smooth() -> void:
	_sync_mods()
	var n := pieces.size()
	if n < 3:
		return
	var lens: Array = []
	for i in n:
		lens.append(maxf(C, float((geo[i].cells as Array).size()) * C))
	var up: Array = []
	var dn: Array = []
	for i in n:
		up.append(maxf(0.0, float(mods_h[i])))
		dn.append(minf(0.0, float(mods_h[i])))
	var grade := 0.12
	# Sind mindestens zwei Teile markiert, werden nur diese angepasst (John) – der Rest der Strecke bleibt, wie er ist
	var only := {}
	var si := _sel_indices()
	if si.size() >= 2:
		for i in si:
			only[int(i)] = true
		# Markierung: Wellen ganz raus – die Höhe läuft gleichmäßig vom Teil vor der Markierung bis zum Teil danach
		# (nach Länge verteilt). Der Start bleibt, wo er ist.
		var first := int(si[0])
		var last := int(si[si.size() - 1])
		var pa := first - 1
		var pb := last + 1
		if not closed:
			pa = maxi(pa, -1)
			pb = mini(pb, n)
		var ha := float(mods_h[posmod(pa, n)]) if (closed or pa >= 0) else float(mods_h[first])
		var hb := float(mods_h[posmod(pb, n)]) if (closed or pb < n) else float(mods_h[last])
		var la := float(lens[posmod(pa, n)]) * 0.5 if (closed or pa >= 0) else 0.0
		var xs: Array = []
		var x := la
		for i in si:
			x += float(lens[int(i)]) * 0.5
			xs.append(x)
			x += float(lens[int(i)]) * 0.5
		var X := x + (float(lens[posmod(pb, n)]) * 0.5 if (closed or pb < n) else 0.0)
		var mh2: Array = mods_h.duplicate()
		var ch2 := 0
		for k in si.size():
			var i := int(si[k])
			if i == 0:
				continue
			var v := snappedf(lerpf(ha, hb, float(xs[k]) / maxf(1.0, X)), 0.5)
			if absf(v - float(mods_h[i])) > 0.01:
				ch2 += 1
			mh2[i] = v
		_close_list()
		if ch2 == 0:
			_say("Markierte Teile sind schon eben" + _wave_hint(si))
			return
		_tool_commit(pieces.duplicate(), mh2, mods_t.duplicate(), mods_tun.duplicate(), range(n), start_piece)
		_say("Geglättet: %d markierte Teile zu einer gleichmäßigen Rampe%s%s" % [ch2, _wave_hint(si), "" if bad.is_empty() else " – rot: dort kreuzt sich jetzt etwas"])
		return
	for _pass in 3:
		for i in n:
			if not only.is_empty() and not only.has(i):
				continue
			var j := i - 1
			if j < 0:
				if not closed:
					continue
				j = n - 1
			var lim := grade * float(lens[i])
			up[i] = maxf(float(up[i]), float(up[j]) - lim)
			dn[i] = minf(float(dn[i]), float(dn[j]) + lim)
		for i in range(n - 1, -1, -1):
			if not only.is_empty() and not only.has(i):
				continue
			var j := i + 1
			if j >= n:
				if not closed:
					continue
				j = 0
			var lim := grade * float(lens[i])
			up[i] = maxf(float(up[i]), float(up[j]) - lim)
			dn[i] = minf(float(dn[i]), float(dn[j]) + lim)
	var mh: Array = []
	var changed := 0
	for i in n:
		var v := snappedf(float(up[i]) + float(dn[i]), 0.5)
		if i == 0:
			v = float(mods_h[0])   # Start bleibt, wo er ist
		if absf(v - float(mods_h[i])) > 0.01:
			changed += 1
		mh.append(v)
	# bleibt an den Rändern der Markierung noch ein Sprung, reicht die markierte Länge für eine flache Rampe nicht
	var steep := false
	if not only.is_empty():
		for i in only.keys():
			for j in [int(i) - 1, int(i) + 1]:
				var jj := posmod(j, n)
				if (j < 0 or j >= n) and not closed:
					continue
				if absf(float(mh[i]) - float(mh[jj])) > grade * float(lens[i]) * 2.5 + 0.6:
					steep = true
	var wo := "markierte " if not only.is_empty() else ""
	if changed == 0:
		_close_list()
		_say(("Markierte Teile sind schon glatt" if not only.is_empty() else "Schon glatt – keine Sprünge gefunden") + (" – für eine flachere Rampe mehr Teile markieren" if steep else ""))
		return
	var idx: Array = range(n)
	_tool_commit(pieces.duplicate(), mh, mods_t.duplicate(), mods_tun.duplicate(), idx, start_piece)
	_close_list()
	_say("Geglättet: %d %sTeile zu Rampen angepasst%s%s" % [changed, wo, " – noch steil: mehr Teile markieren" if steep else "", "" if bad.is_empty() else " – rot: dort kreuzt sich jetzt etwas"])


# Ende liegt eine oder mehrere Etagen zu hoch/tief: gerade Stücke werden zu „Berg runter“ bzw. „Berg hoch“
# (gleich lang: „Lang“ ↔ Berg, oder zwei „Gerade“ hintereinander ↔ ein Berg), bis der Rundkurs aufgeht.
func _tool_level() -> void:
	_sync_mods()
	var e: Dictionary = geo[geo.size() - 1].next
	var dl := int(e.l)
	if dl == 0:
		_say("Die Höhe am Ende passt schon" + ("" if closed else " – offen ist die Strecke woanders"))
		_close_list()
		return
	var want := "runter" if dl > 0 else "hoch"
	var list := pieces.duplicate()
	var mh := mods_h.duplicate()
	var mt := mods_t.duplicate()
	var mtun := mods_tun.duplicate()
	var o2n: Array = range(pieces.size())
	var need := absi(dl)
	var done := 0
	var extra := "hoch" if dl > 0 else "runter"   # davon ist eins zu viel drin
	# 1) überzähliges „Berg hoch“ (bzw. „runter“) wird wieder flach – gleich lang, ändert die Form nicht
	# 2) „Lang“ wird zum Berg   3) zwei „Gerade“ hintereinander werden ein Berg   4) Kuppe wird zum Berg
	for rule in ["extra", "lang", "pair", "kuppe"]:
		var i := list.size() - 1
		while i >= 1 and done < need:
			if rule == "extra" and list[i] == extra:
				list[i] = "lang"
				done += 1
			elif rule == "lang" and list[i] == "lang":
				list[i] = want
				done += 1
			elif rule == "kuppe" and list[i] == "kuppe":
				list[i] = want
				done += 1
			elif rule == "pair" and list[i] == "gerade" and i - 1 >= 1 and list[i - 1] == "gerade":
				list[i - 1] = want
				list.remove_at(i)
				mh.remove_at(i)
				mt.remove_at(i)
				mtun.remove_at(i)
				for k in o2n.size():
					if int(o2n[k]) >= i:
						o2n[k] = maxi(0, int(o2n[k]) - 1)
				done += 1
				i -= 1
			i -= 1
	if done < need:
		_say("Keine passenden Geraden gefunden – setz von Hand ein „Berg %s“ ein" % ("runter" if dl > 0 else "hoch"))
		_close_list()
		return
	var ch := _chain(list, mh, mt)
	if not ch.closed:
		_say("Höhe ausgeglichen – offen ist die Strecke aber noch woanders")
	var ns := start_piece if start_piece < list.size() else 0
	_tool_commit(list, mh, mt, mtun, o2n, ns)
	_close_list()
	if closed:
		_say("Höhe ausgeglichen – Rundkurs geschlossen ✓")


# Rote Markierung „Hier offen“: wenn das Ende schon am Start ankommt, aber nicht passt (Etage oder Richtung) –
# sonst sieht man von oben keine Lücke
var gap_mark: Node3D = null


func _update_gap_mark() -> void:
	var show := false
	var e: Dictionary = {}
	if not closed and geo.size() > 1:
		e = geo[geo.size() - 1].next
		show = absi(int(e.c.x)) + absi(int(e.c.y)) <= 1
	if not show:
		if gap_mark != null and is_instance_valid(gap_mark):
			gap_mark.visible = false
		return
	if gap_mark == null or not is_instance_valid(gap_mark):
		gap_mark = Node3D.new()
		world.add_child(gap_mark)
		var col := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 9.0
		cm.bottom_radius = 9.0
		cm.height = 40.0
		col.mesh = cm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1.0, 0.15, 0.1, 0.55)
		m.no_depth_test = true
		col.material_override = m
		col.position = Vector3(0, 20.0, 0)
		gap_mark.add_child(col)
		var lb := Label3D.new()
		lb.name = "L"
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.fixed_size = true
		lb.pixel_size = 0.0008
		lb.font_size = 40
		lb.outline_size = 12
		lb.width = 420.0
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb.modulate = Color(1.0, 0.45, 0.35)
		lb.position = Vector3(0, 44.0, 0)
		gap_mark.add_child(lb)
	gap_mark.visible = true
	gap_mark.global_position = _socket_pos(e)
	var why := "Hier offen"
	if int(e.l) != 0:
		why = "Hier offen: Ende %d Etage%s zu %s" % [absi(int(e.l)), "" if absi(int(e.l)) == 1 else "n", "hoch" if int(e.l) > 0 else "tief"]
	elif int(e.h) != 0:
		why = "Hier offen: falsche Richtung"
	(gap_mark.get_node("L") as Label3D).text = why
