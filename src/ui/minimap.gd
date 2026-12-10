class_name Minimap
extends PanelContainer
## Overview map: terrain, towns, industries, roads, rail, stations and
## vehicles, plus the camera's view area. Click or drag to move the camera.

const SCALE := 2

var hud
var game: Game
var world: World
var map: MapData
var tex_rect: TextureRect
var overlay: Control
var img: Image
var tex: ImageTexture
var show_vehicles := true
var show_industry_labels := false
var _dirty := true
var _rebuild_t := 0.0
var _draw_t := 0.0
var _dragging := false

func setup(h, g: Game) -> void:
	hud = h
	game = g
	world = g.world
	map = world.map
	add_theme_stylebox_override("panel", UI.panel_style(Color(0.09, 0.11, 0.14, 0.93), 8))
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := UI.vbox(4)
	add_child(v)
	var top := UI.hbox(4)
	v.add_child(top)
	top.add_child(UI.label("Map", 13, UI.DIM))
	top.add_child(UI.spacer())
	var vb := UI.button("Vehicles", func(): show_vehicles = not show_vehicles, "Show vehicles on the map")
	vb.toggle_mode = true
	vb.button_pressed = true
	top.add_child(vb)
	var lb := UI.button("Labels", func(): show_industry_labels = not show_industry_labels; overlay.queue_redraw(), "Show industry names")
	lb.toggle_mode = true
	top.add_child(lb)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(map.w * SCALE, map.h * SCALE)
	v.add_child(holder)
	img = Image.create(map.w * SCALE, map.h * SCALE, false, Image.FORMAT_RGB8)
	tex_rect = TextureRect.new()
	tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	holder.add_child(tex_rect)
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.draw.connect(_draw_overlay)
	overlay.gui_input.connect(_input_map)
	overlay.tooltip_text = "Click or drag to move the camera"
	holder.add_child(overlay)
	world.tiles_changed.connect(func(_r): _dirty = true)
	world.town_grew.connect(func(_t, _i): _dirty = true)
	_rebuild()

func _process(dt: float) -> void:
	_rebuild_t -= dt
	if _dirty and _rebuild_t <= 0.0:
		_rebuild()
	_draw_t -= dt
	if _draw_t <= 0.0:
		_draw_t = 0.15
		overlay.queue_redraw()

func _rebuild() -> void:
	_dirty = false
	_rebuild_t = 1.0
	var road_c := Color(0.42, 0.42, 0.44)
	var rail_c := Color(0.85, 0.83, 0.78)
	var house_c := Color(0.82, 0.55, 0.42)
	var stn_c := Color(1.0, 0.85, 0.2)
	var depot_c := Color(0.95, 0.55, 0.2)
	var ind_c := Color(0.75, 0.35, 0.85)
	for y in map.h:
		for x in map.w:
			var i := map.idx(x, y)
			var lvl := map.tile_min(x, y)
			var col: Color
			var g: int = map.ground[i]
			if map.is_water(x, y):
				col = Color(0.2, 0.42, 0.62)
			else:
				col = TerrainMesher.ground_color(g, x, y, lvl)
				if map.trees[i] > 0:
					col = col.lerp(Color(0.12, 0.3, 0.14), 0.15 * map.trees[i])
				# Height shading: light from the north-west.
				var slope := map.corner(x, y, 0) - map.corner(x, y, 2)
				col = col.lightened(0.06 * slope) if slope > 0 else col.darkened(-0.06 * slope)
				col = col.lightened(lvl * 0.012)
			var k := map.occ_kind(i)
			if k == C.Occ.HOUSE:
				col = house_c
			elif k == C.Occ.INDUSTRY:
				col = ind_c
			elif k == C.Occ.STATION:
				col = stn_c
			elif k == C.Occ.DEPOT:
				col = depot_c
			elif map.rail[i] != 0:
				col = rail_c
			elif map.road[i] != 0:
				col = road_c
			if map.bridge_over.has(i):
				col = Color(0.75, 0.72, 0.66)
			img.fill_rect(Rect2i(x * SCALE, y * SCALE, SCALE, SCALE), col)
	if tex == null:
		tex = ImageTexture.create_from_image(img)
		tex_rect.texture = tex
	else:
		tex.update(img)

func _draw_overlay() -> void:
	var font := overlay.get_theme_default_font()
	for t in world.towns:
		var p := Vector2(t.cx + 0.5, t.cy + 0.5) * SCALE
		overlay.draw_string_outline(font, p + Vector2(-30, -6), t.name, HORIZONTAL_ALIGNMENT_CENTER, 60, 11, 4, Color(0, 0, 0, 0.85))
		overlay.draw_string(font, p + Vector2(-30, -6), t.name, HORIZONTAL_ALIGNMENT_CENTER, 60, 11, Color.WHITE)
	if show_industry_labels:
		for ind in world.industries:
			var p: Vector2 = ind.center() * SCALE
			var nm: String = C.INDUSTRIES[ind.type].name
			overlay.draw_string_outline(font, p + Vector2(-40, 14), nm, HORIZONTAL_ALIGNMENT_CENTER, 80, 10, 3, Color(0, 0, 0, 0.85))
			overlay.draw_string(font, p + Vector2(-40, 14), nm, HORIZONTAL_ALIGNMENT_CENTER, 80, 10, Color(0.95, 0.8, 1.0))
	if show_vehicles:
		for v in world.vehicle_order:
			if v.in_depot:
				continue
			var wp: Vector3 = v.world_position()
			var col := Color(1, 0.3, 0.25) if v.is_train else Color(0.4, 0.9, 1.0)
			if v == game.vview.selected:
				overlay.draw_circle(Vector2(wp.x, wp.z) * SCALE, 4.5, Color.WHITE)
			overlay.draw_rect(Rect2(Vector2(wp.x, wp.z) * SCALE - Vector2(1.5, 1.5), Vector2(3, 3)), col)
	var cs: Array = game.rig.view_corners(get_viewport_rect().size)
	var pts := PackedVector2Array()
	var lim := Vector2(map.w, map.h) * SCALE
	for c in cs:
		pts.append((Vector2(c.x, c.z) * SCALE).clamp(Vector2(-4, -4), lim + Vector2(4, 4)))
	pts.append(pts[0])
	overlay.draw_polyline(pts, Color(1, 1, 1, 0.9), 1.5)

func _input_map(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_dragging = ev.pressed
		if ev.pressed:
			_jump(ev.position)
		overlay.accept_event()
	elif ev is InputEventMouseMotion and _dragging:
		_jump(ev.position)
		overlay.accept_event()

func _jump(p: Vector2) -> void:
	var t := p / SCALE
	game.rig.set_follow(null)
	game.rig.look_at_tile(clampf(t.x, 0, map.w), clampf(t.y, 0, map.h))
