class_name RailNet
extends RefCounted
var world: World
func _init(w: World) -> void:
	world = w
func begin_tick() -> void:
	pass
func topology_changed() -> void:
	pass
func edge_occupied(_t: Vector2i, _e: int) -> bool:
	return false
