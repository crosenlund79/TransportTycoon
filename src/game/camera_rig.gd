class_name CameraRig
extends Node3D
## Orbiting strategy camera: pan (WASD / arrows / right-drag / screen edge),
## rotate (Q/E / middle-drag), zoom (wheel, toward the cursor), smooth
## interpolation, and vehicle following. Pitch steepens as it zooms out.

signal follow_ended()

const MIN_DIST := 2.2
const MAX_DIST := 150.0

var map: MapData
var cam: Camera3D
var target := Vector3(64, 0, 64)
var yaw := deg_to_rad(45.0)
var dist := 26.0
var _t_target := Vector3(64, 0, 64)
var _t_yaw := deg_to_rad(45.0)
var _t_dist := 26.0
var _dragging_pan := false
var _dragging_rot := false
var follow: Object = null      # vehicle with world_position()
var chase := true              # while following, swing round behind the direction of travel
var _last_follow_pos := Vector3.INF
var edge_scroll := false
var keyboard_enabled := true

func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 34.0
	cam.near = 0.05
	cam.far = 600.0
	add_child(cam)
	cam.make_current()

func setup(m: MapData) -> void:
	map = m

func look_at_tile(x: float, y: float, d: float = -1.0, instant := false) -> void:
	_t_target = Vector3(x, 0, y)
	if d > 0:
		_t_dist = d
	if instant:
		target = _t_target
		dist = _t_dist
		yaw = _t_yaw

func set_follow(v: Object) -> void:
	follow = v
	chase = true
	_last_follow_pos = Vector3.INF
	if v != null:
		_t_dist = minf(_t_dist, 6.0)

func pitch_for(d: float) -> float:
	var t := clampf((d - MIN_DIST) / 60.0, 0.0, 1.0)
	return lerpf(deg_to_rad(22.0), deg_to_rad(58.0), sqrt(t))

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom(0.86, mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom(1.0 / 0.86, mb.position)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging_pan = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging_rot = mb.pressed
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if _dragging_pan:
			var k := _t_dist * 0.0028
			_pan(Vector2(-mm.relative.x, -mm.relative.y) * k)
		elif _dragging_rot:
			_t_yaw -= mm.relative.x * 0.006
			chase = false
			_t_dist = clampf(_t_dist * (1.0 + mm.relative.y * 0.003), MIN_DIST, MAX_DIST)

func _zoom(f: float, mouse: Vector2) -> void:
	var before := _t_dist
	_t_dist = clampf(_t_dist * f, MIN_DIST, MAX_DIST)
	if follow != null:
		return
	# Zoom toward the point under the cursor.
	var hit = pick_ground(mouse)
	if hit != null and f < 1.0:
		var frac := 1.0 - _t_dist / before
		_t_target = _t_target.lerp(Vector3(hit.x, 0, hit.z), frac)

func _pan(d: Vector2) -> void:
	if follow != null:
		follow = null
		follow_ended.emit()
	var fwd := Vector3(-sin(_t_yaw), 0, -cos(_t_yaw))
	var right := Vector3(cos(_t_yaw), 0, -sin(_t_yaw))
	_t_target += right * d.x + fwd * -d.y
	_t_target.x = clampf(_t_target.x, 0, map.w)
	_t_target.z = clampf(_t_target.z, 0, map.h)

func _process(dt: float) -> void:
	if keyboard_enabled and not _text_focus():
		var mv := Vector2.ZERO
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): mv.y -= 1
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): mv.y += 1
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): mv.x -= 1
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): mv.x += 1
		if edge_scroll and DisplayServer.window_is_focused():
			var mp := get_viewport().get_mouse_position()
			var vs := get_viewport().get_visible_rect().size
			if mp.x < 4: mv.x -= 1
			if mp.x > vs.x - 4: mv.x += 1
			if mp.y < 4: mv.y -= 1
			if mp.y > vs.y - 4: mv.y += 1
		if mv != Vector2.ZERO:
			var spd := (8.0 + _t_dist * 1.1) * dt * (2.5 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
			_pan(Vector2(mv.x, -mv.y) * spd)
		if Input.is_key_pressed(KEY_Q):
			_t_yaw += dt * 1.6
			chase = false
		if Input.is_key_pressed(KEY_E):
			_t_yaw -= dt * 1.6
			chase = false
		if Input.is_key_pressed(KEY_PAGEUP) or Input.is_key_pressed(KEY_EQUAL) or Input.is_key_pressed(KEY_KP_ADD):
			_t_dist = clampf(_t_dist * (1.0 - dt * 1.5), MIN_DIST, MAX_DIST)
		if Input.is_key_pressed(KEY_PAGEDOWN) or Input.is_key_pressed(KEY_MINUS) or Input.is_key_pressed(KEY_KP_SUBTRACT):
			_t_dist = clampf(_t_dist * (1.0 + dt * 1.5), MIN_DIST, MAX_DIST)
	if follow != null:
		if not is_instance_valid(follow) and not (follow is RefCounted):
			follow = null
		else:
			var p: Vector3 = follow.call("world_position")
			_t_target = Vector3(p.x, 0, p.z)
			# Chase view: a three-quarter angle behind the direction of travel.
			if chase and _last_follow_pos != Vector3.INF:
				var mv3 := p - _last_follow_pos
				mv3.y = 0.0
				if mv3.length() > 0.002 and mv3.length() < 2.0:
					var want := atan2(-mv3.x, -mv3.z) + 0.55
					_t_yaw = lerp_angle(_t_yaw, want, 1.0 - exp(-dt * 1.6))
			_last_follow_pos = p
	var k := 1.0 - exp(-dt * 9.0)
	target = target.lerp(_t_target, k)
	yaw = lerp_angle(yaw, _t_yaw, k)
	dist = lerpf(dist, _t_dist, k)
	var ground := 0.0
	if map:
		ground = map.height_at(clampf(target.x, 0, map.w - 0.01), clampf(target.z, 0, map.h - 0.01))
		if follow != null:
			ground = follow.call("world_position").y + 0.12
	target.y = lerpf(target.y, ground, k)
	var pitch := pitch_for(dist)
	var off := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.global_position = target + off
	cam.look_at(target, Vector3.UP)
	# Keep the camera above the terrain at low zoom.
	if map:
		var cp := cam.global_position
		var gh := map.height_at(clampf(cp.x, 0, map.w - 0.01), clampf(cp.z, 0, map.h - 0.01))
		if cp.y < gh + 0.6:
			cam.global_position.y = gh + 0.6
			cam.look_at(target, Vector3.UP)

func _text_focus() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit

## Ray-march the height field; returns Vector3 world hit or null.
func pick_ground(screen: Vector2):
	if map == null or cam == null:
		return null
	var o := cam.project_ray_origin(screen)
	var d := cam.project_ray_normal(screen)
	var t := 0.0
	if d.y < -0.01:
		t = maxf(0.0, (o.y - 7.0) / -d.y)
	var step := 0.2
	var prev_above := true
	var p := o
	for i in 2000:
		p = o + d * t
		var inside := p.x >= 0 and p.z >= 0 and p.x < map.w and p.z < map.h
		var gh := map.height_at(clampf(p.x, 0, map.w - 0.01), clampf(p.z, 0, map.h - 0.01)) if inside else -1.6
		if p.y <= gh:
			# Refine
			var lo := t - step
			var hi := t
			for k in 8:
				var mid := (lo + hi) * 0.5
				var pm := o + d * mid
				var gm := map.height_at(clampf(pm.x, 0, map.w - 0.01), clampf(pm.z, 0, map.h - 0.01))
				if pm.y <= gm:
					hi = mid
				else:
					lo = mid
			var hp := o + d * hi
			if hp.x < 0 or hp.z < 0 or hp.x >= map.w or hp.z >= map.h:
				return null
			return hp
		t += step
		if t > 800:
			break
	var _u := prev_above
	return null

## Visible ground rectangle corners (for the minimap frustum).
func view_corners(vp_size: Vector2) -> Array:
	var out: Array = []
	for s in [Vector2(0, 0), Vector2(vp_size.x, 0), Vector2(vp_size.x, vp_size.y), Vector2(0, vp_size.y)]:
		var o := cam.project_ray_origin(s)
		var d := cam.project_ray_normal(s)
		if d.y > -0.01:
			d.y = -0.01
		var t := (target.y - o.y) / d.y
		out.append(o + d * t)
	return out
