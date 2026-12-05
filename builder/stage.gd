extends Control
## Fläche über der 3D-Ansicht des Baukastens: nimmt gezogene Teile an (Drag & Drop)

var builder: Node


func _can_drop_data(at: Vector2, data: Variant) -> bool:
	if data is Dictionary and (data as Dictionary).has("piece"):
		return builder.drag_over(str(data.piece), at)
	return false


func _drop_data(at: Vector2, data: Variant) -> void:
	builder.drag_drop(str(data.piece), at)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and builder:
		builder.drag_end()
