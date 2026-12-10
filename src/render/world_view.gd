class_name WorldView
extends Node3D
## Renders the static world in 16x16-tile chunks (terrain, infrastructure,
## buildings, trees) and rebuilds only chunks touched by changes.

var world: World
var terrain_mat: ShaderMaterial
var obj_mat: ShaderMaterial
var water_mat: ShaderMaterial
var foliage_mat: ShaderMaterial      # instanced trees (tint in INSTANCE_CUSTOM)
var plant_mat: ShaderMaterial        # merged hedges and ground detail
var detail_range := 46.0
var pool_mat: ShaderMaterial
var pool_mesh: ArrayMesh
var chunks := {}
var dirty := {}
var tree_meshes: Array = []
var water_inst: MeshInstance3D
var industry_root: Node3D
var industry_views := {}
var shadow_trees := true
var ground_img: Image
var mask_img: Image
var ground_tex: ImageTexture
var mask_tex: ImageTexture
var _tex_dirty := Rect2i()

func setup(w: World) -> void:
	world = w
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = load("res://shaders/terrain.gdshader")
	terrain_mat.set_shader_parameter("map_size", Vector2(w.map.w, w.map.h))
	var imgs := TerrainMesher.data_images(w.map)
	ground_img = imgs[0]
	mask_img = imgs[1]
	ground_tex = ImageTexture.create_from_image(ground_img)
	mask_tex = ImageTexture.create_from_image(mask_img)
	terrain_mat.set_shader_parameter("ground_tex", ground_tex)
	terrain_mat.set_shader_parameter("mask_tex", mask_tex)
	obj_mat = ShaderMaterial.new()
	obj_mat.shader = load("res://shaders/obj.gdshader")
	water_mat = ShaderMaterial.new()
	water_mat.shader = load("res://shaders/water.gdshader")
	foliage_mat = ShaderMaterial.new()
	foliage_mat.shader = load("res://shaders/foliage.gdshader")
	plant_mat = ShaderMaterial.new()
	plant_mat.shader = foliage_mat.shader
	plant_mat.set_shader_parameter("instanced", false)
	plant_mat.set_shader_parameter("sway_strength", 0.6)
	for k in Nature.KINDS:
		tree_meshes.append(Nature.tree_mesh(k))
	pool_mat = ShaderMaterial.new()
	pool_mat.shader = load("res://shaders/pool.gdshader")
	pool_mesh = pool_quad(1.6)
	var nc := ceili(float(w.map.w) / C.CHUNK)
	for cy in nc:
		for cx in nc:
			_rebuild_chunk(cx, cy, 15)
	water_inst = MeshInstance3D.new()
	water_inst.mesh = TerrainMesher.build_water(w.map)
	water_inst.material_override = water_mat
	water_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water_inst)
	_add_surroundings(w.map)
	industry_root = Node3D.new()
	add_child(industry_root)
	for ind in w.industries:
		var iv := IndustryView.new()
		industry_root.add_child(iv)
		iv.setup(w, ind, obj_mat)
		industry_views[ind.id] = iv
	w.tiles_changed.connect(_on_tiles_changed)

## Low land outside the playable map so the world does not end in the sky.
func _add_surroundings(map: MapData) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.36, 0.52, 0.28)
	var y := -0.25
	var W := float(map.w)
	var H := float(map.h)
	var R := 260.0
	# Four slabs around the map, each a quad sloping down from the map edge.
	var quads := [
		[Vector3(-R, y - 2.0, -R), Vector3(W + R, y - 2.0, -R), Vector3(W, y, 0), Vector3(0, y, 0)],
		[Vector3(0, y, H), Vector3(W, y, H), Vector3(W + R, y - 2.0, H + R), Vector3(-R, y - 2.0, H + R)],
		[Vector3(-R, y - 2.0, -R), Vector3(0, y, 0), Vector3(0, y, H), Vector3(-R, y - 2.0, H + R)],
		[Vector3(W, y, 0), Vector3(W + R, y - 2.0, -R), Vector3(W + R, y - 2.0, H + R), Vector3(W, y, H)],
	]
	for q in quads:
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.set_normal(Vector3.UP)
			st.add_vertex(q[idx])
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _on_tiles_changed(r: Rect2i) -> void:
	_tex_dirty = r if _tex_dirty.size == Vector2i.ZERO else _tex_dirty.merge(r)
	var x0 := maxi(0, r.position.x - 1) / C.CHUNK
	var y0 := maxi(0, r.position.y - 1) / C.CHUNK
	var x1 := mini(world.map.w - 1, r.end.x) / C.CHUNK
	var y1 := mini(world.map.h - 1, r.end.y) / C.CHUNK
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			dirty[Vector2i(cx, cy)] = 15

func _process(_dt: float) -> void:
	if _tex_dirty.size != Vector2i.ZERO:
		TerrainMesher.update_images(world.map, ground_img, mask_img, _tex_dirty)
		ground_tex.update(ground_img)
		mask_tex.update(mask_img)
		_tex_dirty = Rect2i()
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
		ch = {"terrain": MeshInstance3D.new(), "infra": MeshInstance3D.new(), "build": MeshInstance3D.new(),
			"hedge": MeshInstance3D.new(), "detail": MeshInstance3D.new(), "trees": []}
		ch.terrain.material_override = terrain_mat
		ch.infra.material_override = obj_mat
		ch.build.material_override = obj_mat
		ch.hedge.material_override = plant_mat
		ch.detail.material_override = plant_mat
		ch.detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ch.detail.visibility_range_end = detail_range
		ch.detail.visibility_range_end_margin = 6.0
		ch.detail.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		for n in ["terrain", "infra", "build", "hedge", "detail"]:
			add_child(ch[n])
		var pm := MultiMeshInstance3D.new()
		pm.multimesh = MultiMesh.new()
		pm.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		pm.multimesh.mesh = pool_mesh
		pm.material_override = pool_mat
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pm)
		ch["pools"] = pm
		for k in Nature.KINDS:
			var mmi := MultiMeshInstance3D.new()
			mmi.material_override = foliage_mat
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = tree_meshes[k]
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow_trees else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			ch.trees.append(mmi)
		chunks[key] = ch
	ch.terrain.mesh = TerrainMesher.build_chunk(world.map, cx, cy)
	ch.infra.mesh = InfraMesher.build_chunk(world, cx, cy)
	ch.build.mesh = BuildingMesher.build_chunk(world.map, world.buildings, cx, cy)
	var lamps := InfraMesher.lamp_points(world, cx, cy)
	var pmm: MultiMesh = ch.pools.multimesh
	pmm.instance_count = lamps.size()
	for j in lamps.size():
		pmm.set_instance_transform(j, Transform3D(Basis(), lamps[j] - Vector3(0, 0.29, 0)))
	ch.hedge.mesh = Nature.hedges_chunk(world.map, cx, cy)
	ch.detail.mesh = Nature.dressing_chunk(world.map, cx, cy)
	var tr := Nature.tree_instances(world.map, cx, cy)
	for k in Nature.KINDS:
		var mm: MultiMesh = ch.trees[k].multimesh
		var xfs: Array = tr[k][0]
		var tints: PackedColorArray = tr[k][1]
		mm.instance_count = xfs.size()
		for j in xfs.size():
			mm.set_instance_transform(j, xfs[j])
			mm.set_instance_custom_data(j, tints[j])

## Flat ground quad (UV 0..1) used for light pools, centred on the origin.
static func pool_quad(size: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := size * 0.5
	var pts := [Vector3(-h, 0.03, -h), Vector3(h, 0.03, -h), Vector3(h, 0.03, h), Vector3(-h, 0.03, h)]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uvs[i])
		st.set_normal(Vector3.UP)
		st.add_vertex(pts[i])
	return st.commit()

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
