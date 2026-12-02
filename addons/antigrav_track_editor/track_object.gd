@tool
class_name AGTrackObject
extends Resource
## Ein Objekt auf der Strecke: Boost-Streifen oder Hindernis.
## Es wird über zwei Werte platziert und richtet sich automatisch an Fahrbahn, Höhe und Neigung aus:
## Position entlang der Strecke (Meter oder Prozent) und seitliche Position (−1 links … 0 Mitte … 1 rechts).

enum Kind { BOOST, OBSTACLE }

## Art des Objekts
@export var kind: Kind = Kind.BOOST:
	set(v):
		kind = v
		emit_changed()

## Position entlang der Strecke (in Metern ab Punkt 0 oder in Prozent der Rundenlänge)
@export var offset: float = 0.0:
	set(v):
		offset = v
		emit_changed()

## true: „offset“ ist in Prozent (0–100) statt in Metern
@export var use_percent: bool = false:
	set(v):
		use_percent = v
		emit_changed()

## −1 = ganz links, 0 = Mitte, 1 = ganz rechts (bezogen auf die Fahrbahnbreite an dieser Stelle)
@export_range(-1.0, 1.0, 0.01) var lateral: float = 0.0:
	set(v):
		lateral = clampf(v, -1.0, 1.0)
		emit_changed()

## Länge entlang der Fahrtrichtung in Metern
@export_range(0.5, 60.0, 0.1, "or_greater") var length: float = 8.0:
	set(v):
		length = maxf(0.5, v)
		emit_changed()

## Breite quer zur Fahrtrichtung in Metern
@export_range(0.5, 30.0, 0.1, "or_greater") var width: float = 3.0:
	set(v):
		width = maxf(0.5, v)
		emit_changed()

## Höhe (nur Hindernisse)
@export_range(0.2, 10.0, 0.1, "or_greater") var height: float = 1.2:
	set(v):
		height = maxf(0.2, v)
		emit_changed()


static func make(k: Kind, off: float, lat: float = 0.0) -> AGTrackObject:
	var o := AGTrackObject.new()
	o.kind = k
	o.offset = off
	o.lateral = lat
	if k == Kind.OBSTACLE:
		o.length = 1.6
		o.width = 2.2
		o.height = 1.3
	else:
		o.length = 10.0
		o.width = 3.2
	return o


func get_props() -> Dictionary:
	return {"kind": kind, "offset": offset, "use_percent": use_percent, "lateral": lateral,
		"length": length, "width": width, "height": height}


func set_props(p: Dictionary) -> void:
	for k in p:
		set(k, p[k])


func describe() -> String:
	var nm := "Boost" if kind == Kind.BOOST else "Hindernis"
	var pos := ("%.1f %%" % offset) if use_percent else ("%.0f m" % offset)
	var side := "Mitte"
	if lateral < -0.05:
		side = "links %.2f" % lateral
	elif lateral > 0.05:
		side = "rechts %.2f" % lateral
	return "%s · %s · %s" % [nm, pos, side]
