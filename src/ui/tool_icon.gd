class_name ToolIcon
extends Control
## Small vector icons drawn in code for toolbar buttons.

var kind := ""
var col := Color(0.92, 0.93, 0.95)

func _init(k: String = "") -> void:
	kind = k
	custom_minimum_size = Vector2(30, 30)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var s := size
	var c := s * 0.5
	var w := s.x
	var line := 2.0
	var road := Color(0.55, 0.57, 0.6)
	var rail := Color(0.75, 0.6, 0.45)
	match kind:
		"inspect":
			draw_arc(c - Vector2(3, 3), w * 0.24, 0, TAU, 20, col, line, true)
			draw_line(c + Vector2(3, 3), c + Vector2(w * 0.38, w * 0.38), col, 3.0, true)
		"road":
			draw_rect(Rect2(c.x - w * 0.22, 2, w * 0.44, s.y - 4), road)
			for k in 3:
				draw_rect(Rect2(c.x - 1, 4 + k * s.y * 0.32, 2, s.y * 0.18), Color(0.95, 0.9, 0.6))
		"rail":
			for k in 5:
				draw_line(Vector2(c.x - w * 0.3, 3 + k * (s.y - 6) / 4.0), Vector2(c.x + w * 0.3, 3 + k * (s.y - 6) / 4.0), rail, 2.5)
			draw_line(Vector2(c.x - w * 0.17, 1), Vector2(c.x - w * 0.17, s.y - 1), col, 2.0)
			draw_line(Vector2(c.x + w * 0.17, 1), Vector2(c.x + w * 0.17, s.y - 1), col, 2.0)
		"station":
			draw_rect(Rect2(3, c.y + 2, w - 6, 6), Color(0.7, 0.68, 0.62))
			draw_rect(Rect2(5, 6, w - 10, 3), Color(0.8, 0.35, 0.3))
			draw_line(Vector2(7, 9), Vector2(7, c.y + 2), col, 2.0)
			draw_line(Vector2(w - 7, 9), Vector2(w - 7, c.y + 2), col, 2.0)
			draw_line(Vector2(2, s.y - 4), Vector2(w - 2, s.y - 4), rail, 2.0)
		"bus", "truck":
			var body := Color(1.0, 0.7, 0.2) if kind == "bus" else Color(0.4, 0.7, 1.0)
			draw_rect(Rect2(3, 8, w - 6, s.y - 16), body)
			if kind == "bus":
				for k in 3:
					draw_rect(Rect2(6 + k * 7, 11, 5, 5), Color(0.15, 0.2, 0.25))
			else:
				draw_rect(Rect2(w - 11, 11, 6, 5), Color(0.15, 0.2, 0.25))
			draw_circle(Vector2(9, s.y - 8), 3.0, Color(0.1, 0.1, 0.1))
			draw_circle(Vector2(w - 9, s.y - 8), 3.0, Color(0.1, 0.1, 0.1))
		"road_depot", "rail_depot":
			var pts := PackedVector2Array([Vector2(3, 13), Vector2(c.x, 3), Vector2(w - 3, 13)])
			draw_colored_polygon(pts, Color(0.75, 0.35, 0.3))
			draw_rect(Rect2(5, 13, w - 10, s.y - 16), Color(0.7, 0.65, 0.55))
			draw_rect(Rect2(c.x - 5, 17, 10, s.y - 20), Color(0.2, 0.2, 0.22))
			if kind == "rail_depot":
				draw_line(Vector2(c.x - 3, s.y - 3), Vector2(c.x - 3, 18), rail, 1.5)
				draw_line(Vector2(c.x + 3, s.y - 3), Vector2(c.x + 3, 18), rail, 1.5)
		"signal":
			draw_line(Vector2(c.x, 8), Vector2(c.x, s.y - 2), Color(0.6, 0.6, 0.62), 2.0)
			draw_rect(Rect2(c.x - 5, 2, 10, 17), Color(0.12, 0.12, 0.14))
			draw_circle(Vector2(c.x, 7), 3.0, Color(1, 0.25, 0.2))
			draw_circle(Vector2(c.x, 14), 3.0, Color(0.3, 1, 0.4))
		"bridge_road", "bridge_rail":
			draw_rect(Rect2(2, 10, w - 4, 4), road if kind == "bridge_road" else rail)
			draw_arc(Vector2(c.x, s.y + 4), w * 0.42, PI * 1.1, PI * 1.9, 14, col, 2.0, true)
			draw_line(Vector2(6, 14), Vector2(6, s.y - 2), col, 2.0)
			draw_line(Vector2(w - 6, 14), Vector2(w - 6, s.y - 2), col, 2.0)
			draw_rect(Rect2(0, s.y - 6, w, 6), Color(0.3, 0.5, 0.75))
		"demolish":
			draw_line(Vector2(6, 6), Vector2(w - 6, s.y - 6), Color(1, 0.45, 0.35), 3.0, true)
			draw_line(Vector2(w - 6, 6), Vector2(6, s.y - 6), Color(1, 0.45, 0.35), 3.0, true)
		"vehicles":
			draw_rect(Rect2(4, 9, w - 8, 12), Color(0.45, 0.7, 1.0))
			draw_circle(Vector2(9, 22), 3.0, col)
			draw_circle(Vector2(w - 9, 22), 3.0, col)
		"finance":
			draw_circle(c, w * 0.36, Color(0.95, 0.78, 0.3))
			draw_string(get_theme_default_font(), c + Vector2(-4, 6), "$", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.3, 0.2, 0.05))
		"guide":
			draw_circle(c, w * 0.38, Color(0.35, 0.6, 0.95))
			draw_string(get_theme_default_font(), c + Vector2(-3, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
		"news":
			draw_rect(Rect2(5, 5, w - 10, s.y - 10), Color(0.85, 0.85, 0.8))
			for k in 3:
				draw_line(Vector2(8, 10 + k * 5), Vector2(w - 8, 10 + k * 5), Color(0.3, 0.3, 0.3), 1.5)
		"menu":
			for k in 3:
				draw_line(Vector2(6, 9 + k * 6), Vector2(w - 6, 9 + k * 6), col, 2.5)
		"stations":
			draw_rect(Rect2(5, 8, w - 10, s.y - 14), Color(0.8, 0.35, 0.3))
			draw_rect(Rect2(8, 12, w - 16, 6), Color(0.95, 0.9, 0.8))
		"pause":
			draw_rect(Rect2(c.x - 7, 7, 5, s.y - 14), col)
			draw_rect(Rect2(c.x + 2, 7, 5, s.y - 14), col)
