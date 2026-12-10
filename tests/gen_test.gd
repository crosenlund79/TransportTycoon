extends SceneTree
func _initialize() -> void:
	var w := World.new()
	WorldGen.generate(w, 12345)
	print("towns: ", w.towns.map(func(t): return "%s pop %d houses %d" % [t.name, t.population, t.houses.size()]))
	print("industries: ", w.industries.size())
	for ind in w.industries:
		print("  ", ind.name, " @", ind.x, ",", ind.y, " rate ", ind.rate)
	var roads := 0
	for i in w.map.road.size():
		if w.map.road[i] != 0: roads += 1
	print("road tiles: ", roads, " bridges: ", w.map.bridges.size())
	quit()
