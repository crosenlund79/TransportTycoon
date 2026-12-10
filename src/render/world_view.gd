class_name WorldView
extends Node3D
## Renders the static world in 16x16-tile chunks (terrain, infrastructure,
## buildings, trees) and rebuilds only chunks touched by changes.

var world: World
var terrain_mat: ShaderMaterial
var obj_mat: ShaderMaterial
var water_mat: ShaderMaterial
var chunks := {}
var dirty := {}
var tree_meshes: Array = []
var water_inst: MeshInstance3D
var industry_root: Node3D
var industry_views := {}
var shadow_trees := true

func setup(w: World) -> void:
	world = w
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = load("res://shaders/terrain.gdshader")
	terrain_mat.set_shader_parameter("map_size", Vector2(w.map.w, w.map.h))
	obj_mat = ShaderMaterial.new()
	obj_mat.shader = load("res://shaders/obj.gdshader")
	water_mat = ShaderMaterial.new()
	water_mat.shader = load("res://shaders/water.gdshader")
	for k in 3:
		tree_meshes.append(BuildingMesher.tree_mesh(k))
	var nc := ceili(float(w.map.w) / C.CHUNK)
	for cy in nc:
		for cx in nc:
			_rebuild_chunk(cx, cy, 15)
	water_inst = MeshInstance3D.new()
	water_inst.mesh = TerrainMesher.build_water(w.map)
	water_inst.material_override = water_mat
	water_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water_inst)
	industry_root = Node3D.new()
	add_child(industry_root)
	for ind in w.industries:
		var iv := IndustryView.new()
		industry_root.add_child(iv)
		iv.setup(w, ind, obj_mat)
		industry_views[ind.id] = iv
	w.tiles_changed.connect(_on_tiles_changed)

func _on_tiles_changed(r: Rect2i) -> void:
	var x0 := maxi(0, r.position.x - 1) / C.CHUNK
	var y0 := maxi(0, r.position.y - 1) / C.CHUNK
	var x1 := mini(world.map.w - 1, r.end.x) / C.CHUNK
	var y1 := mini(world.map.h - 1, r.end.y) / C.CHUNK
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			dirty[Vector2i(cx, cy)] = 15

func _process(_dt: float) -> void:
	var n := 0
	for k in dirty.keys():
		_rebuild_chunk(k.x, k.y, dirty[k])
		dirty.erase(k)
		n += 1
		if n >= 6:
			break

func _rebuild_chunk(cx: int, cy: int, _flags: int) -> void:
	var key := Vector2i(cx, cy)
	var ch: Dictionary = chunks.get(key, {})
	if ch.is_empty():
		ch = {"terrain": MeshInstance3D.new(), "infra": MeshInstance3D.new(), "build": MeshInstance3D.new(), "trees": []}
		ch.terrain.material_override = terrain_mat
		ch.infra.material_override = obj_mat
		ch.build.material_override = obj_mat
		add_child(ch.terrain)
		add_child(ch.infra)
		add_child(ch.build)
		for k in 3:
			var mmi := MultiMeshInstance3D.new()
			mmi.material_override = obj_mat
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = tree_meshes[k]
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow_trees else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			ch.trees.append(mmi)
		chunks[key] = ch
	ch.terrain.mesh = TerrainMesher.build_chunk(world.map, cx, cy)
	ch.infra.mesh = InfraMesher.build_chunk(world, cx, cy)
	ch.build.mesh = BuildingMesher.build_chunk(world.map, world.buildings, cx, cy)
	var tr := BuildingMesher.tree_transforms(world.map, cx, cy)
	for k in 3:
		var mm: MultiMesh = ch.trees[k].multimesh
		mm.instance_count = tr[k].size()
		for j in tr[k].size():
			mm.set_instance_transform(j, tr[k][j])

func set_tree_shadows(on: bool) -> void:
	shadow_trees = on
	for ch in chunks.values():
		for mmi in ch.trees:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func set_grid(on: bool) -> void:
	terrain_mat.set_shader_parameter("show_grid", on)

func set_highlight(tex: Texture2D) -> void:
	if tex == null:
		terrain_mat.set_shader_parameter("highlight_on", false)
	else:
		terrain_mat.set_shader_parameter("highlight", tex)
		terrain_mat.set_shader_parameter("highlight_on", true)
