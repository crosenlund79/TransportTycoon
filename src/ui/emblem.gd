class_name Emblem
extends Control
## The game's mark, drawn procedurally: a winged locomotive wheel in brass on
## an ink roundel. Scales from a 22 px window badge to the title screen.

@export var wings := true
var color := UI.ACCENT
var ink := Color(0.05, 0.065, 0.09)

func _ready() -> void:
	resized.connect(queue_redraw)

func _draw() -> void:
	var c := size * 0.5
	var R := minf(size.y * 0.46, size.x / (4.4 if wings else 2.0))
	if R <= 1.0:
		return
	var brass := color
	var dark := color.darkened(0.35)
	if wings:
		for side in [-1.0, 1.0]:
			for k in 3:
				var y0: float = c.y - R * 0.42 + k * R * 0.34
				var x0: float = c.x + side * R * 0.82
				var x1: float = c.x + side * R * (2.15 - k * 0.38)
				var th := R * (0.2 - k * 0.025)
				var pts := PackedVector2Array([Vector2(x0, y0 - th * 0.5), Vector2(x1, y0 - th * 0.15 - k * R * 0.05),
					Vector2(x1 - side * R * 0.12, y0 + th * 0.5 - k * R * 0.05), Vector2(x0, y0 + th * 0.5)])
				draw_colored_polygon(pts, brass if k == 0 else brass.lerp(dark, 0.3 * k))
	draw_circle(c, R, ink)
	draw_arc(c, R * 0.9, 0, TAU, 40, brass, maxf(1.5, R * 0.17), true)
	draw_arc(c, R * 0.995, 0, TAU, 40, dark, maxf(1.0, R * 0.05), true)
	var spokes := 8
	for k in spokes:
		var a := TAU * k / spokes + 0.2
		draw_line(c + Vector2(cos(a), sin(a)) * R * 0.2, c + Vector2(cos(a), sin(a)) * R * 0.8, brass, maxf(1.0, R * 0.09), true)
	# counterweight crescent and crank pin, as on a driving wheel
	draw_arc(c, R * 0.6, PI * 0.15, PI * 0.85, 12, dark, maxf(1.0, R * 0.22), true)
	draw_circle(c, R * 0.24, brass)
	draw_circle(c, R * 0.1, ink)
	draw_circle(c + Vector2(0, -R * 0.52), R * 0.09, brass.lightened(0.3))
