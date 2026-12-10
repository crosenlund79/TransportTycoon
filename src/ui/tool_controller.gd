class_name ToolController
extends Node
## Mouse interaction with the world: inspection clicks and every construction
## tool. Shows a ghost of what would be built, tints affected tiles green or
## red, and reports the cost (or the reason it cannot be built) at the cursor.

signal tool_changed(tool: String)

const TOOLS := {
	"inspect": "Inspect",
	"road": "Build road",
	"rail": "Build railway track",
	"station": "Build railway station",
	"bus": "Build bus stop",
	"truck": "Build truck stop",
	"road_depot": "Build road vehicle depot",
	"rail_depot": "Build train depot",
	"signal": "Build or change signals",
	"bridge_road": "Build road bridge",
	"bridge_rail": "Build rail bridge",
	"demolish": "Demolish",
}

var hud
var world: World
var game: Game
var tool := "inspect"
var hover := Vector2i(-1, -1)
var hover_world := Vector3.ZERO
var drag_start := Vector2i(-1, -1)
var dragging := false
var rot := 0                # orientation for stations / stops (axis) / depots (entry edge)
var station_len := 4
var station_platforms := 1
var plan := {}
var plan_key := ""
var ghost: MeshInstance3D
var ghost_mat: ShaderMaterial
var overlay_img: Image
var overlay_tex: ImageTexture
var _overlay_dirty := false
var _overlay_tiles: Array = []
var _catch_station := -1

func setup(h, g: Game) -> void:
	hud = h
	game = g
	world = g.world
	ghost = MeshInstance3D.new()
	ghost_mat = ShaderMaterial.new()
	ghost_mat.shader = load("res://shaders/ghost.gdshader")
	ghost.material_override = ghost_mat
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(ghost)
	overlay_img = Image.create(world.map.w, world.map.h, false, Image.FORMAT_RGBA8)
	overlay_img.fill(Color(0, 0, 0, 0))
	overlay_tex = ImageTexture.create_from_image(overlay_img)

func set_tool(t: String) -> void:
	tool = t
	dragging = false
	plan = {}
	plan_key = ""
	ghost.mesh = null
	_clear_overlay()
	hud.set_cursor_info("", UI.TEXT)
	game.view.set_grid(t != "inspect")
	tool_changed.emit(t)
	_update_preview()

func building() -> bool:
	return tool != "inspect"

# =============================================================================
# Input
# =============================================================================

func handle_input(ev: InputEvent) -> bool:
	if ev is InputEventMouseMotion:
		_update_hover(ev.position)
		return false
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_update_hover(mb.position)
			if mb.pressed:
				return _press(mb)
			else:
				return _release()
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and dragging:
			dragging = false
			_update_preview()
			return true
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var k := ev as InputEventKey
		if k.keycode == KEY_R and tool in ["station", "bus", "truck", "road_depot", "rail_depot"]:
			rot = (rot + 1) % (4 if tool.ends_with("depot") else 2)
			plan_key = ""
			_update_preview()
			return true
		if k.keycode == KEY_ESCAPE and tool != "inspect":
			set_tool("inspect")
			return true
	return false

func _update_hover(screen: Vector2) -> void:
	var hit = game.rig.pick_ground(screen)
	var t := Vector2i(-1, -1)
	if hit != null:
		hover_world = hit
		t = Vector2i(int(floor(hit.x)), int(floor(hit.z)))
	if tool == "signal" or t != hover:
		hover = t
		_update_preview()

func _press(_mb: InputEventMouseButton) -> bool:
	if tool == "inspect":
		var v = game.vview.pick(get_viewport().get_mouse_position(), game.rig.cam)
		if v != null:
			hud.open_vehicle(v)
			return true
		if hover.x >= 0:
			hud.inspect_tile(hover)
		return true
	if hover.x < 0:
		return true
	if tool in ["road", "rail", "bridge_road", "bridge_rail", "demolish"]:
		dragging = true
		drag_start = hover
		plan_key = ""
		_update_preview()
		return true
	_commit()
	return true

func _release() -> bool:
	if not dragging:
		return tool != "inspect"
	_commit()          # uses the drag plan, so the drag ends afterwards
	dragging = false
	plan_key = ""
	_update_preview()
	return true

# =============================================================================
# Preview
# =============================================================================

func _update_preview() -> void:
	if tool == "inspect":
		_inspect_hover()
		return
	if hover.x < 0:
		ghost.mesh = null
		hud.set_cursor_info("", UI.TEXT)
		_clear_overlay()
		return
	var key := "%s|%s|%s|%d|%d|%d|%d" % [tool, hover, drag_start if dragging else Vector2i(-9, -9), rot, station_len, station_platforms, _signal_edge() if tool == "signal" else -1]
	if key == plan_key:
		return
	plan_key = key
	_clear_overlay()
	var b := world.builder
	var mb := MB.new()
	plan = {}
	match tool:
		"road":
			var a := drag_start if dragging else hover
			plan = b.plan_road(a, hover) if a != hover else _single_road(hover)
			if plan.ok:
				_ghost_road(mb, plan.steps)
		"rail":
			var a2 := drag_start if dragging else hover
			if a2 == hover:
				plan = {"ok": true, "cost": 0.0, "err": "", "hint": "Drag to lay track"}
				_tile_mark(hover, true)
			else:
				plan = b.plan_rail(a2, hover)
				if plan.ok:
					_ghost_rail(mb, plan.steps)
		"bridge_road", "bridge_rail":
			var a3 := drag_start if dragging else hover
			if a3 == hover:
				plan = {"ok": true, "cost": 0.0, "err": "", "hint": "Drag from one bank to the other"}
				_tile_mark(hover, true)
			else:
				plan = b.plan_bridge(a3, hover, "road" if tool == "bridge_road" else "rail")
				if plan.ok:
					_ghost_bridge(mb, plan.bridge)
		"station":
			var r := _station_rect()
			plan = b.plan_station(r, rot)
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					_tile_mark(Vector2i(x, y), plan.ok)
			if plan.ok:
				_mark_catchment(r, C.STATION_CATCHMENT[C.STile.RAIL])
		"bus", "truck":
			var kind := C.STile.BUS if tool == "bus" else C.STile.TRUCK
			plan = b.plan_stop(hover, kind, rot)
			_tile_mark(hover, plan.ok)
			if plan.ok:
				_mark_catchment(Rect2i(hover, Vector2i.ONE), C.STATION_CATCHMENT[kind])
				_ghost_axis(mb, hover, plan.axis)
		"road_depot", "rail_depot":
			var kind2 := "road" if tool == "road_depot" else "rail"
			var e := _depot_entry(kind2)
			plan = b.plan_depot(hover, kind2, e)
			plan["entry"] = e
			_tile_mark(hover, plan.ok)
			if plan.ok:
				_ghost_door(mb, hover, e)
		"signal":
			var e2 := _signal_edge()
			var p := b.signal_piece(hover, e2)
			if p < 0:
				plan = Builder.fail("Signals go on plain track pieces (not on junctions, stations or depots)")
			else:
				var m: int = world.map.signal_mask_at(hover.x, hover.y, e2)
				plan = {"ok": true, "cost": C.COST.signal if m == 0 else 0.0, "err": "", "edge": e2,
					"hint": ["Add a one-way signal", "Turn the signal around", "Make it two-way", "Remove the signal"][[0, 1, 2, 3][_mask_step(m, e2)]]}
			_tile_mark(hover, plan.ok)
			if plan.ok:
				_ghost_edge(mb, hover, e2)
		"demolish":
			var r2 := _drag_rect()
			plan = b.plan_demolish(r2)
			for y in range(r2.position.y, r2.end.y):
				for x in range(r2.position.x, r2.end.x):
					_tile_mark(Vector2i(x, y), plan.ok, true)
	ghost.mesh = mb.commit()
	ghost_mat.set_shader_parameter("color", Color(0.35, 1.0, 0.45, 0.5) if plan.get("ok", false) else Color(1.0, 0.3, 0.25, 0.5))
	_flush_overlay()
	_show_cost()

func _mask_step(m: int, e: int) -> int:
	var leaving := 1 if MapData.edge_positive(e) else 2
	if m == 0:
		return 0
	if m == leaving:
		return 1
	if m == 3 - leaving:
		return 2
	return 3

func _show_cost() -> void:
	if plan.is_empty():
		hud.set_cursor_info("", UI.TEXT)
		return
	if not plan.ok:
		hud.set_cursor_info(plan.err, UI.BAD)
		return
	var cost: float = plan.get("cost", 0.0)
	var txt := ""
	if plan.has("hint"):
		txt = plan.hint
		if cost > 0:
			txt += "  (%s)" % C.money(cost)
	elif tool == "demolish":
		txt = "Demolish: %s" % C.money(cost) if cost > 0 else "Nothing to demolish"
	else:
		txt = "Cost: %s" % C.money(cost)
	if tool in ["station", "bus", "truck", "road_depot", "rail_depot"]:
		txt += "   [R] rotate"
	if cost > world.company.money and cost > 0:
		hud.set_cursor_info("%s  - not enough money" % txt, UI.BAD)
	else:
		hud.set_cursor_info(txt, UI.TEXT if tool != "demolish" else UI.WARN)

func _inspect_hover() -> void:
	# Show catchment of a hovered station.
	var sid := -1
	if hover.x >= 0:
		var st := world.station_at(hover.x, hover.y)
		if st:
			sid = st.id
	if sid != _catch_station:
		_catch_station = sid
		_clear_overlay()
		if sid >= 0:
			show_station_catchment(world.stations[sid])
		_flush_overlay()

func show_station_catchment(st: Station) -> void:
	for t in st.catchment:
		_overlay_set(t % world.map.w, t / world.map.w, Color(0.35, 0.75, 1.0, 0.32))
	for t2 in st.tiles:
		_overlay_set(t2 % world.map.w, t2 / world.map.w, Color(1.0, 0.85, 0.3, 0.5))

func _single_road(t: Vector2i) -> Dictionary:
	return {"ok": true, "cost": 0.0, "err": "", "steps": [], "hint": "Drag to build road"}

func _station_rect() -> Rect2i:
	# Rot 0: platforms run north-south.
	var w := station_platforms if rot == 0 else station_len
	var h := station_len if rot == 0 else station_platforms
	return Rect2i(hover.x - w / 2, hover.y - h / 2, w, h)

func _drag_rect() -> Rect2i:
	var a := drag_start if dragging else hover
	var x0 := mini(a.x, hover.x)
	var y0 := mini(a.y, hover.y)
	return Rect2i(x0, y0, absi(a.x - hover.x) + 1, absi(a.y - hover.y) + 1)

func _depot_entry(kind: String) -> int:
	var s := world.builder.suggest_depot_entry(hover, kind)
	if s >= 0 and rot == 0:
		return s
	return (rot + (s if s >= 0 else 0)) % 4

func _signal_edge() -> int:
	var lx := hover_world.x - hover.x - 0.5
	var lz := hover_world.z - hover.y - 0.5
	if absf(lx) > absf(lz):
		return C.E if lx > 0 else C.W
	return C.S if lz > 0 else C.N

# =============================================================================
# Commit
# =============================================================================

func _commit() -> void:
	_update_preview()
	if plan.is_empty() or plan.has("hint") and plan.get("cost", 0.0) == 0.0 and tool in ["road", "rail", "bridge_road", "bridge_rail"]:
		return
	if not plan.ok:
		hud.notify(plan.err, World.Note.BAD)
		hud.play_ui("error")
		return
	var b := world.builder
	var r := {}
	match tool:
		"road":
			r = b.build_road(drag_start, hover)
		"rail":
			r = b.build_rail(drag_start, hover)
		"bridge_road", "bridge_rail":
			r = b.build_bridge(drag_start, hover, "road" if tool == "bridge_road" else "rail")
		"station":
			r = b.build_station(_station_rect(), rot)
		"bus", "truck":
			r = b.build_stop(hover, C.STile.BUS if tool == "bus" else C.STile.TRUCK, rot)
		"road_depot", "rail_depot":
			r = b.build_depot(hover, "road" if tool == "road_depot" else "rail", plan.entry)
		"signal":
			r = b.cycle_signal(hover, plan.edge)
		"demolish":
			r = b.demolish(_drag_rect())
	if r.get("ok", false):
		hud.play_build(Vector3(hover.x + 0.5, hover_world.y, hover.y + 0.5), tool == "demolish")
		if r.get("cost", 0.0) > 0:
			hud.float_text(Vector3(hover.x + 0.5, hover_world.y + 0.4, hover.y + 0.5), "-" + C.money(r.cost), UI.BAD)
		hud.on_built(tool, r)
	else:
		hud.notify(r.get("err", "Cannot build here"), World.Note.BAD)
		hud.play_ui("error")
	plan_key = ""
	_update_preview()

# =============================================================================
# Ghost geometry
# =============================================================================

func _seg(mb: MB, a: Vector3, b: Vector3, w: float = 0.12) -> void:
	var d := b - a
	var L := d.length()
	if L < 0.001:
		return
	var f := d / L
	var r := f.cross(Vector3.UP).normalized()
	var basis := Basis(r, Vector3.UP, -f)
	mb.box(Transform3D(basis, (a + b) * 0.5), Vector3(w, 0.05, L + w * 0.5), Color.WHITE)

func _ghost_rail(mb: MB, steps: Array) -> void:
	for s in steps:
		var x: int = s[0]
		var y: int = s[1]
		_tile_mark(Vector2i(x, y), true)
		if s[6] != null:
			_ghost_bridge(mb, s[6])
			continue
		var p: int = s[2]
		var lvl: int = s[4]
		var pe: Array = Track.PIECE_EDGES[p]
		var a: Vector2 = Track.EDGE_PT[pe[0]]
		var bpt: Vector2 = Track.EDGE_PT[pe[1]]
		var hy := lvl * C.H_STEP + 0.06
		if lvl == Builder.NONE:
			hy = world.map.surface_y(x, y, 0.5, 0.5) + 0.06
		var ya := hy
		var yb := hy
		if lvl == Builder.NONE or p <= 1:
			ya = _edge_y(x, y, pe[0], lvl) + 0.06
			yb = _edge_y(x, y, pe[1], lvl) + 0.06
		_seg(mb, Vector3(x + a.x, ya, y + a.y), Vector3(x + bpt.x, yb, y + bpt.y))

func _edge_y(x: int, y: int, e: int, lvl: int) -> float:
	if lvl != Builder.NONE:
		return lvl * C.H_STEP
	var el := world.map.edge_level(x, y, e)
	if el == MapData.NO_LEVEL:
		return world.map.surface_y(x, y, 0.5, 0.5)
	return el * C.H_STEP

func _ghost_road(mb: MB, steps: Array) -> void:
	for s in steps:
		if s is Dictionary:
			_ghost_bridge(mb, s.bridge)
			continue
		var x: int = s[0]
		var y: int = s[1]
		_tile_mark(Vector2i(x, y), true)
		var bits: int = s[2]
		var lvl: int = s[3]
		var cy := (lvl * C.H_STEP if lvl != Builder.NONE else world.map.surface_y(x, y, 0.5, 0.5)) + 0.06
		var c := Vector3(x + 0.5, cy, y + 0.5)
		for e in 4:
			if bits & (1 << e):
				var ep: Vector2 = RoadGeo.EDGE_MID[e]
				var ey := _edge_y(x, y, e, lvl) + 0.06
				_seg(mb, c, Vector3(x + ep.x, ey, y + ep.y), 0.3)

func _ghost_bridge(mb: MB, bd: Dictionary) -> void:
	var y: float = bd.level * C.H_STEP + 0.1
	var n: int = bd.n
	var a := Vector3(bd.x, y, bd.y + 0.5) if bd.axis == 1 else Vector3(bd.x + 0.5, y, bd.y)
	var b := a + (Vector3(n, 0, 0) if bd.axis == 1 else Vector3(0, 0, n))
	_seg(mb, a, b, 0.5)
	for k in n:
		var tx: int = bd.x + (k if bd.axis == 1 else 0)
		var ty: int = bd.y + (k if bd.axis == 0 else 0)
		_tile_mark(Vector2i(tx, ty), true)

func _ghost_axis(mb: MB, t: Vector2i, axis: int) -> void:
	var y := world.map.surface_y(t.x, t.y, 0.5, 0.5) + 0.08
	if axis == 0:
		_seg(mb, Vector3(t.x + 0.5, y, t.y), Vector3(t.x + 0.5, y, t.y + 1), 0.25)
	else:
		_seg(mb, Vector3(t.x, y, t.y + 0.5), Vector3(t.x + 1, y, t.y + 0.5), 0.25)

func _ghost_door(mb: MB, t: Vector2i, e: int) -> void:
	var y := world.map.surface_y(t.x, t.y, 0.5, 0.5) + 0.08
	var c := Vector3(t.x + 0.5, y, t.y + 0.5)
	var ep: Vector2 = RoadGeo.EDGE_MID[e]
	_seg(mb, c, Vector3(t.x + ep.x, y, t.y + ep.y), 0.2)
	mb.box(Transform3D(Basis(), c), Vector3(0.6, 0.3, 0.6), Color.WHITE)

func _ghost_edge(mb: MB, t: Vector2i, e: int) -> void:
	var ep: Vector2 = RoadGeo.EDGE_MID[e]
	var p := Vector3(t.x + ep.x, world.map.surface_y(t.x, t.y, clampf(ep.x, 0, 1), clampf(ep.y, 0, 1)), t.y + ep.y)
	mb.box(Transform3D(Basis(), p), Vector3(0.12, 0.5, 0.12), Color.WHITE)

# =============================================================================
# Overlay (terrain tint)
# =============================================================================

func _tile_mark(t: Vector2i, ok: bool, demolish := false) -> void:
	var col := Color(0.3, 0.95, 0.4, 0.38) if ok else Color(1.0, 0.25, 0.2, 0.45)
	if demolish and ok:
		col = Color(1.0, 0.55, 0.15, 0.42)
	_overlay_set(t.x, t.y, col)

func _mark_catchment(r: Rect2i, rad: int) -> void:
	for y in range(r.position.y - rad, r.end.y + rad):
		for x in range(r.position.x - rad, r.end.x + rad):
			if r.has_point(Vector2i(x, y)):
				continue
			_overlay_set(x, y, Color(0.35, 0.75, 1.0, 0.22))

func _overlay_set(x: int, y: int, col: Color) -> void:
	if not world.map.inb(x, y):
		return
	overlay_img.set_pixel(x, y, col)
	_overlay_tiles.append(Vector2i(x, y))
	_overlay_dirty = true

func _clear_overlay() -> void:
	for t in _overlay_tiles:
		overlay_img.set_pixel(t.x, t.y, Color(0, 0, 0, 0))
	if not _overlay_tiles.is_empty():
		_overlay_dirty = true
	_overlay_tiles.clear()

func _flush_overlay() -> void:
	if not _overlay_dirty:
		return
	_overlay_dirty = false
	overlay_tex.update(overlay_img)
	game.view.set_highlight(overlay_tex if not _overlay_tiles.is_empty() else null)
