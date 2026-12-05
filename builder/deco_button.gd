extends Control
## Knopf für ein Deko-Objekt mit kleinem gezeichnetem Bild.
## Antippen = Objekt in die Hand nehmen (danach auf die Stelle tippen), Ziehen = direkt an die Stelle bringen.

var builder: Node
var deco_id := ""
var active := false
var _down := false
var _down_pos := Vector2.ZERO


func _ready() -> void:
	custom_minimum_size = Vector2(92, 128)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP


func _draw() -> void:
	var r := Rect2(Vector2(4, 4), Vector2(size.x - 8, size.x - 8))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.3, 0.2, 0.1, 0.95) if (_down or active) else Color(0.1, 0.11, 0.16, 0.95)
	sb.border_color = Color(1, 0.65, 0.3) if active else Color(1, 1, 1, 0.18)
	sb.set_border_width_all(3 if active else 2)
	sb.set_corner_radius_all(14)
	draw_style_box(sb, r)
	var c := r.get_center()
	var s := r.size.x / 84.0
	var g := Color(0.8, 0.82, 0.88)
	var o := Color(1.0, 0.62, 0.3)
	var cy := Color(0.4, 0.95, 1.0)
	match deco_id:
		"boostpad":
			draw_rect(Rect2(c + Vector2(-14, -26) * s, Vector2(28, 52) * s), Color(0.1, 0.25, 0.3))
			for k in 3:
				var y := c.y + (16 - k * 14) * s
				draw_polyline(PackedVector2Array([Vector2(c.x - 10 * s, y), Vector2(c.x, y - 9 * s), Vector2(c.x + 10 * s, y)]), Color(0.3, 0.95, 1.0), 4.0 * s, true)
		"waffe":
			draw_rect(Rect2(c + Vector2(-5, -30) * s, Vector2(10, 58) * s), Color(0.6, 0.4, 1.0, 0.5))
			draw_arc(c + Vector2(0, -14) * s, 14 * s, 0, TAU, 24, Color(0.4, 1.0, 0.8), 3 * s)
			draw_arc(c + Vector2(0, 14) * s, 14 * s, 0, TAU, 24, Color(1.0, 0.5, 0.8), 3 * s)
		"rakete":
			draw_rect(Rect2(c + Vector2(-6, -18) * s, Vector2(12, 40) * s), g)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -32) * s, c + Vector2(-6, -18) * s, c + Vector2(6, -18) * s]), g)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-6, 14) * s, c + Vector2(-13, 24) * s, c + Vector2(-6, 22) * s]), o)
			draw_colored_polygon(PackedVector2Array([c + Vector2(6, 14) * s, c + Vector2(13, 24) * s, c + Vector2(6, 22) * s]), o)
		"schuessel":
			draw_arc(c + Vector2(0, -6) * s, 22 * s, PI * 0.1, PI * 0.9, 16, g, 5 * s)
			draw_line(c + Vector2(0, 6) * s, c + Vector2(0, 26) * s, g, 4 * s)
			draw_line(c + Vector2(-12, 26) * s, c + Vector2(12, 26) * s, g, 4 * s)
			draw_line(c + Vector2(0, 6) * s, c + Vector2(0, -14) * s, o, 2 * s)
		"habitat":
			draw_arc(c + Vector2(0, 14) * s, 24 * s, PI, TAU, 18, g, 5 * s)
			draw_line(c + Vector2(-28, 14) * s, c + Vector2(28, 14) * s, g, 4 * s)
			draw_rect(Rect2(c + Vector2(-5, 2) * s, Vector2(10, 12) * s), cy)
		"antenne":
			draw_line(c + Vector2(0, 28) * s, c + Vector2(0, -28) * s, g, 4 * s)
			for k in 3:
				draw_line(c + Vector2(-10 + k * 2, -12 + k * 10) * s, c + Vector2(10 - k * 2, -12 + k * 10) * s, g, 3 * s)
			draw_circle(c + Vector2(0, -30) * s, 4 * s, Color(1, 0.2, 0.15))
		"felsen":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-26, 20) * s, c + Vector2(-16, -6) * s, c + Vector2(2, -14) * s, c + Vector2(20, -2) * s, c + Vector2(26, 20) * s]), Color(0.55, 0.53, 0.5))
		"tribuene":
			for k in 4:
				draw_rect(Rect2(c + Vector2(-28, 16 - k * 10) * s, Vector2(56, 8) * s), g if k % 2 == 0 else Color(0.9, 0.5, 0.25))
			draw_line(c + Vector2(-30, -26) * s, c + Vector2(30, -22) * s, o, 4 * s)
		"zielbogen":
			draw_line(c + Vector2(-24, 26) * s, c + Vector2(-24, -18) * s, g, 5 * s)
			draw_line(c + Vector2(24, 26) * s, c + Vector2(24, -18) * s, g, 5 * s)
			draw_rect(Rect2(c + Vector2(-28, -26) * s, Vector2(56, 12) * s), Color(0.15, 0.15, 0.18))
			for k in 6:
				draw_rect(Rect2(c + Vector2(-26 + k * 9, -24 + (k % 2) * 4) * s, Vector2(4.5, 4) * s), Color.WHITE)
		"lampe":
			draw_line(c + Vector2(-6, 28) * s, c + Vector2(-6, -24) * s, g, 4 * s)
			draw_line(c + Vector2(-6, -24) * s, c + Vector2(14, -24) * s, g, 4 * s)
			draw_rect(Rect2(c + Vector2(8, -22) * s, Vector2(12, 5) * s), Color(1, 0.85, 0.5))
		"werbetafel":
			draw_rect(Rect2(c + Vector2(-28, -20) * s, Vector2(56, 26) * s), Color(0.1, 0.07, 0.15))
			draw_rect(Rect2(c + Vector2(-28, -20) * s, Vector2(56, 26) * s), Color(1, 0.35, 0.85), false, 3 * s)
			draw_line(c + Vector2(-14, 6) * s, c + Vector2(-14, 28) * s, g, 4 * s)
			draw_line(c + Vector2(14, 6) * s, c + Vector2(14, 28) * s, g, 4 * s)
		"tonne":
			draw_rect(Rect2(c + Vector2(-13, -18) * s, Vector2(26, 40) * s), Color(0.85, 0.35, 0.15))
			draw_line(c + Vector2(-13, -6) * s, c + Vector2(13, -6) * s, Color(0.3, 0.12, 0.05), 3 * s)
			draw_line(c + Vector2(-13, 8) * s, c + Vector2(13, 8) * s, Color(0.3, 0.12, 0.05), 3 * s)
		"kegel":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -24) * s, c + Vector2(-14, 20) * s, c + Vector2(14, 20) * s]), Color(1, 0.5, 0.1))
			draw_line(c + Vector2(-8, 2) * s, c + Vector2(8, 2) * s, Color.WHITE, 4 * s)
			draw_line(c + Vector2(-20, 22) * s, c + Vector2(20, 22) * s, Color(0.2, 0.2, 0.2), 4 * s)
		"baum":
			draw_line(c + Vector2(0, 28) * s, c + Vector2(0, 4) * s, Color(0.45, 0.3, 0.18), 6 * s)
			draw_circle(c + Vector2(0, -8) * s, 18 * s, Color(0.25, 0.55, 0.22))
			draw_circle(c + Vector2(10, -18) * s, 11 * s, Color(0.3, 0.62, 0.26))
		"hochhaus":
			draw_rect(Rect2(c + Vector2(-14, -30) * s, Vector2(28, 58) * s), Color(0.15, 0.16, 0.2))
			for yy in 5:
				for xx in 3:
					if (xx + yy) % 2 == 0:
						draw_rect(Rect2(c + Vector2(-10 + xx * 8, -25 + yy * 11) * s, Vector2(4, 5) * s), Color(1, 0.85, 0.5))
		"luftschiff":
			draw_set_transform(c, 0.0, Vector2(1.0, 0.45))
			draw_circle(Vector2.ZERO, 28 * s, g)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_rect(Rect2(c + Vector2(-6, 10) * s, Vector2(12, 6) * s), o)
	var f := get_theme_default_font()
	var nm := str(builder.DecoLib.CAT[deco_id].name)
	var fs := 17
	var tw := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2((size.x - tw) * 0.5, size.y - 6), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.85))


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_down = true
			_down_pos = e.position
		else:
			if _down and e.position.distance_to(_down_pos) < 20.0 and Rect2(Vector2.ZERO, size).has_point(e.position):
				builder.pick_deco(deco_id)
			_down = false
		queue_redraw()


func _get_drag_data(_at: Vector2) -> Variant:
	_down = false
	queue_redraw()
	var pv := Control.new()
	pv.set_script(load("res://builder/deco_button.gd"))
	pv.set("builder", builder)
	pv.set("deco_id", deco_id)
	pv.size = size
	pv.modulate = Color(1, 1, 1, 0.85)
	var holder := Control.new()
	holder.add_child(pv)
	pv.position = -size * 0.5
	set_drag_preview(holder)
	return {"deco": deco_id}
