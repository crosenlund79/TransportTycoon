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
	pool_mesh = pool_quad(1.05)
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

## Land outside the playable map so the world does not end in the sky: a
## ring that starts exactly at the map's edge heights (hiding the terrain
## skirts) and slopes gently down and away to the horizon.
func _add_surroundings(map: MapData) -> void:
	var W := map.w
	var H := map.h
	var pts: Array = []      # [position on the edge, outward normal]
	var hs := C.H_STEP
	for x in W + 1:
		pts.append([Vector3(x, map.corner(mini(x, W - 1), 0, 0 if x < W else 1) * hs, 0), Vector3(0, 0, -1)])
	pts.append([pts[-1][0], Vector3(1, 0, -1)])
	for y in H + 1:
		pts.append([Vector3(W, map.corner(W - 1, mini(y, H - 1), 1 if y < H else 2) * hs, y), Vector3(1, 0, 0)])
	pts.append([pts[-1][0], Vector3(1, 0, 1)])
	for x in range(W, -1, -1):
		pts.append([Vector3(x, map.corner(mini(x, W - 1), H - 1, 3 if x < W else 2) * hs, H), Vector3(0, 0, 1)])
	pts.append([pts[-1][0], Vector3(-1, 0, 1)])
	for y in range(H, -1, -1):
		pts.append([Vector3(0, map.corner(0, mini(y, H - 1), 0 if y < H else 3) * hs, y), Vector3(-1, 0, 0)])
	pts.append([pts[-1][0], Vector3(-1, 0, -1)])
	pts.append(pts[0])
	var rings := [[0.0, 1.0, 0.0], [5.0, 0.55, -0.3], [18.0, 0.2, -0.9], [60.0, 0.0, -1.8], [260.0, 0.0, -2.6]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.36, 0.52, 0.28)
	for i in pts.size() - 1:
		var p0: Vector3 = pts[i][0]
		var n0: Vector3 = pts[i][1]
		var p1: Vector3 = pts[i + 1][0]
		var n1: Vector3 = pts[i + 1][1]
		for r in rings.size() - 1:
			var ra: Array = rings[r]
			var rb: Array = rings[r + 1]
			# beyond the edge, river beds fill in instead of running on as trenches
			var ya0: float = p0.y if r == 0 else maxf(p0.y, 0.0)
			var ya1: float = p1.y if r == 0 else maxf(p1.y, 0.0)
			var a0: Vector3 = Vector3(p0.x, ya0 * ra[1] + ra[2], p0.z) + n0 * ra[0]
			var a1: Vector3 = Vector3(p1.x, ya1 * ra[1] + ra[2], p1.z) + n1 * ra[0]
			var b0: Vector3 = Vector3(p0.x, maxf(p0.y, 0.0) * rb[1] + rb[2], p0.z) + n0 * rb[0]
			var b1: Vector3 = Vector3(p1.x, maxf(p1.y, 0.0) * rb[1] + rb[2], p1.z) + n1 * rb[0]
			for tri in [[a0, b0, b1], [a0, b1, a1]]:
				var nn: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0])
				if nn.length_squared() < 1e-10:
					continue
				nn = nn.normalized()
				if nn.y < 0.0:
					nn = -nn
					tri = [tri[0], tri[2], tri[1]]
				for v in tri:
					st.set_color(col)
					st.set_normal(nn)
					st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = terrain_mat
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
