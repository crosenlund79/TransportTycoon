extends SceneTree
## Prints the positions of towns, industries, stations and vehicles in the
## manual save slot (used to pick screenshot camera positions).
func _initialize() -> void:
	var w: World = SaveGame.load_slot(false)
	for i in w.towns.size():
		var t = w.towns[i]
		print("town %d %s at %s pop %d" % [i, t.name, str(Vector2i(t.cx, t.cy)), t.population])
	for i in w.industries.size():
		var d = w.industries[i]
		print("ind %d %s at %s" % [i, d.name, str(Vector2i(d.x, d.y))])
	for st in w.stations.values():
		print("station %d %s at %s" % [st.id, st.name, str(Vector2i(st.x, st.y))])
	for v in w.vehicle_order:
		var p: Vector3 = v.world_position()
		print("veh %d %s at %.1f,%.1f" % [v.id, v.name, p.x, p.z])
	quit()
