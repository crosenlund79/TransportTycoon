class_name Game
extends Node3D
## In-game root: owns the World simulation and every presentation node.

signal speed_changed(idx: int)

var world: World
var view: WorldView
var rig: CameraRig
var daynight: DayNight
var vview: VehicleView
var speed_idx := 1
var _wind := 0.0

func start(w: World) -> void:
	world = w
	daynight = DayNight.new()
	add_child(daynight)
	daynight.setup(self)
	view = WorldView.new()
	add_child(view)
	view.setup(w)
	rig = CameraRig.new()
	add_child(rig)
	rig.setup(w.map)
	vview = VehicleView.new()
	add_child(vview)
	vview.setup(w, rig)
	if not w.towns.is_empty():
		var t: Town = w.towns[0]
		rig.look_at_tile(t.cx + 0.5, t.cy + 0.5, 26.0, true)

func set_speed(idx: int) -> void:
	speed_idx = clampi(idx, 0, C.SPEEDS.size() - 1)
	speed_changed.emit(speed_idx)

func _process(dt: float) -> void:
	var spd: int = C.SPEEDS[speed_idx]
	if spd > 0 and world:
		world.advance(minf(dt, 0.1) * spd / C.SECONDS_PER_DAY)
	if daynight:
		daynight.advance(dt if spd > 0 else 0.0)
		if vview:
			vview.night = daynight.night_amount
		if rig:
			daynight.set_view_distance(rig.dist)
	_wind += dt
	RenderingServer.global_shader_parameter_set("wind_time", _wind)
