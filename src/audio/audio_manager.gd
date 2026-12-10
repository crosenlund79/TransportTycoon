class_name AudioManager
extends Node
## Plays the procedural sound set: UI sounds, positional one-shots with
## per-kind concurrency limits, engine and rail loops for the vehicles
## nearest the camera, industry machinery, crossing bells and ambience.

const DIR := "res://assets/audio/"
const LOOPS := ["engine_diesel", "engine_steam", "engine_bus", "engine_truck", "rail_run", "industry",
	"amb_day", "amb_night", "crossing_bell"]
const MAX_SHOTS := 14
const MAX_PER_KIND := 3
const VEHICLE_VOICES := 6
const INDUSTRY_VOICES := 2

var streams := {}
var game: Game
var world: World
var ui_players: Array = []
var shot_players: Array = []
var _shot_kind := {}
var veh_engine: Array = []
var veh_rail: Array = []
var ind_players: Array = []
var bell: AudioStreamPlayer3D
var amb_day: AudioStreamPlayer
var amb_night: AudioStreamPlayer
var _t := 0.0
var _next_ui := 0
var _recent := {}           # kind -> last play time (repetition limit)

func _ready() -> void:
	Settings.apply_audio()
	for f in DirAccess.get_files_at(DIR):
		var n := f.trim_suffix(".import")
		if n.ends_with(".wav") and not streams.has(n.get_basename()):
			var s: AudioStreamWAV = load(DIR + n)
			if s == null:
				continue
			if n.get_basename() in LOOPS:
				s = s.duplicate()
				s.loop_mode = AudioStreamWAV.LOOP_FORWARD
				s.loop_begin = 0
				s.loop_end = s.data.size() / 2
			streams[n.get_basename()] = s
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.bus = "Effects"
		add_child(p)
		ui_players.append(p)
	amb_day = _flat("amb_day")
	amb_night = _flat("amb_night")

func _flat(kind: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Effects"
	p.stream = streams.get(kind)
	p.volume_db = -80
	add_child(p)
	return p

func _p3d(max_dist: float = 60.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = "Effects"
	p.max_distance = max_dist
	p.unit_size = 9.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.max_polyphony = 1
	return p

## Connect to a running game. Called again whenever a new game starts.
func attach(g: Game) -> void:
	detach()
	game = g
	world = g.world
	for i in MAX_SHOTS:
		var p := _p3d(80.0)
		g.add_child(p)
		shot_players.append(p)
	for i in VEHICLE_VOICES:
		var e := _p3d(45.0)
		g.add_child(e)
		veh_engine.append({"p": e, "v": null, "kind": ""})
		var r := _p3d(35.0)
		r.stream = streams.get("rail_run")
		g.add_child(r)
		veh_rail.append(r)
	for i in INDUSTRY_VOICES:
		var ip := _p3d(40.0)
		ip.stream = streams.get("industry")
		g.add_child(ip)
		ind_players.append({"p": ip, "id": -1})
	bell = _p3d(30.0)
	bell.stream = streams.get("crossing_bell")
	g.add_child(bell)
	world.vehicle_sound.connect(_on_vehicle_sound)
	amb_day.play()
	amb_night.play()

func detach() -> void:
	if world and world.vehicle_sound.is_connected(_on_vehicle_sound):
		world.vehicle_sound.disconnect(_on_vehicle_sound)
	shot_players.clear()
	veh_engine.clear()
	veh_rail.clear()
	ind_players.clear()
	bell = null
	game = null
	world = null
	if amb_day:
		amb_day.stop()
		amb_night.stop()

func play_ui(kind: String) -> void:
	var s = streams.get("ui_" + kind, streams.get(kind))
	if s == null:
		return
	var now := Time.get_ticks_msec()
	if now - int(_recent.get("ui" + kind, 0)) < 60:
		return
	_recent["ui" + kind] = now
	var p: AudioStreamPlayer = ui_players[_next_ui]
	_next_ui = (_next_ui + 1) % ui_players.size()
	p.stream = s
	p.pitch_scale = randf_range(0.97, 1.03)
	p.volume_db = -6.0
	p.play()

## Positional one-shot. Limits: MAX_PER_KIND voices of one kind, a minimum
## gap between repeats, and silence when far from the camera.
func play_at(kind: String, pos: Vector3, vol_db := 0.0) -> void:
	if game == null or not streams.has(kind):
		return
	var cam := game.rig.cam
	if cam.global_position.distance_to(pos) > 75.0:
		return
	var now := Time.get_ticks_msec()
	if now - int(_recent.get(kind, 0)) < 90:
		return
	_recent[kind] = now
	var active := 0
	var free: AudioStreamPlayer3D = null
	for p in shot_players:
		if p.playing:
			if _shot_kind.get(p) == kind:
				active += 1
		elif free == null:
			free = p
	if active >= MAX_PER_KIND or free == null:
		return
	_shot_kind[free] = kind
	free.stream = streams[kind]
	free.global_position = pos
	free.pitch_scale = randf_range(0.92, 1.08)
	free.volume_db = vol_db
	free.play()

func _on_vehicle_sound(v, kind: String) -> void:
	if game == null or game.speed_idx == 0:
		return
	var pos: Vector3 = v.world_position()
	match kind:
		"horn":
			if v.is_train:
				play_at("horn_steam" if v.units[0].m == "loco_steam" else "horn_diesel", pos, -4.0)
		"start":
			if randf() < 0.25:
				play_at("horn_bus", pos, -8.0)
		"brake":
			play_at("brake", pos, -10.0)
		"load", "unload":
			play_at("load", pos, -8.0)

func _process(dt: float) -> void:
	if game == null or not is_instance_valid(game):
		return
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.2
	var cam := game.rig.cam
	var cp := cam.global_position
	var paused := game.speed_idx == 0
	# Ambience: louder when zoomed in, crossfade with night.
	var near := clampf(1.0 - (game.rig.dist - 6.0) / 70.0, 0.15, 1.0)
	var n := game.daynight.night_amount
	amb_day.volume_db = linear_to_db(maxf(0.0001, near * (1.0 - n) * 0.55))
	amb_night.volume_db = linear_to_db(maxf(0.0001, near * n * 0.5))
	# Vehicles nearest the camera get engine and rail voices.
	var cands: Array = []
	if not paused:
		for v in world.vehicle_order:
			if v.in_depot or v.speed < 0.05 and not v.loading:
				continue
			var d: float = v.world_position().distance_squared_to(cp)
			if d < 50.0 * 50.0:
				cands.append([d, v])
		cands.sort_custom(func(a, b): return a[0] < b[0])
	for i in veh_engine.size():
		var slot: Dictionary = veh_engine[i]
		var p: AudioStreamPlayer3D = slot.p
		var r: AudioStreamPlayer3D = veh_rail[i]
		if i >= cands.size():
			if p.playing:
				p.stop()
			if r.playing:
				r.stop()
			slot.v = null
			continue
		var v = cands[i][1]
		var kind := _engine_kind(v)
		if slot.kind != kind or not p.playing:
			slot.kind = kind
			p.stream = streams.get(kind)
			p.play(randf() * 1.0)
		slot.v = v
		var pos: Vector3 = v.world_position()
		p.global_position = pos
		var f := clampf(v.speed / maxf(0.1, v.max_speed()), 0.0, 1.0)
		p.pitch_scale = 0.75 + 0.6 * f
		p.volume_db = lerpf(-14.0, -4.0, f)
		if v.is_train and f > 0.05:
			r.global_position = pos
			r.pitch_scale = 0.7 + 0.6 * f
			r.volume_db = lerpf(-20.0, -6.0, f)
			if not r.playing:
				r.play(randf() * 1.5)
		elif r.playing:
			r.stop()
	# Industry machinery at the nearest working industries.
	var inds: Array = []
	if not paused:
		for ind in world.industries:
			if not ind.working:
				continue
			var c: Vector2 = ind.center()
			var d := Vector3(c.x, 0, c.y).distance_squared_to(Vector3(cp.x, 0, cp.z))
			inds.append([d, ind])
		inds.sort_custom(func(a, b): return a[0] < b[0])
	for i in ind_players.size():
		var slot: Dictionary = ind_players[i]
		var p: AudioStreamPlayer3D = slot.p
		if i < inds.size() and inds[i][0] < 40.0 * 40.0:
			var ind: Industry = inds[i][1]
			var c: Vector2 = ind.center()
			p.global_position = Vector3(c.x, world.map.height_at(c.x, c.y) + 0.5, c.y)
			p.volume_db = -10.0
			if not p.playing:
				p.play(randf() * 2.0)
		elif p.playing:
			p.stop()
	# Crossing bell at the nearest closed level crossing.
	var best := 1e9
	var bp := Vector3.ZERO
	if not paused:
		for t in world.rail.crossing_res:
			var x: int = t % world.map.w
			var y: int = t / world.map.w
			var wp := Vector3(x + 0.5, world.map.height_at(x + 0.5, y + 0.5), y + 0.5)
			var d := wp.distance_squared_to(cp)
			if d < best:
				best = d
				bp = wp
	if best < 30.0 * 30.0:
		bell.global_position = bp
		bell.volume_db = -8.0
		if not bell.playing:
			bell.play()
	elif bell.playing:
		bell.stop()

func _engine_kind(v) -> String:
	if v.is_train:
		return "engine_steam" if v.units[0].m == "loco_steam" else "engine_diesel"
	return "engine_bus" if v.units[0].m == "bus" else "engine_truck"
