extends Control
## A team badge: a disc in the team colour, a white inner ring, the team's code.

var code := "DET"
var col := Color("d7263d")
var ink := Color.WHITE
var glow := false
var font: Font


func set_team(c: String, colour: Color, ink_colour: Color) -> void:
	code = c
	col = colour
	ink = ink_colour
	queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size / 2.0
	var r := s / 2.0
	if glow:
		for k in 6:
			var t := float(k) / 5.0
			draw_circle(c, r * lerpf(1.45, 1.02, t), Color(col.r, col.g, col.b, 0.05 + 0.05 * t), true, -1.0, true)
	draw_circle(c + Vector2(0, r * 0.06), r, Color(0, 0, 0, 0.4), true, -1.0, true)   # drop shadow
	draw_circle(c, r, col, true, -1.0, true)
	# a soft light band across the top, darker below, like a glossy pin
	draw_arc(c, r * 0.62, PI * 1.15, PI * 1.85, 32, Color(1, 1, 1, 0.12), r * 0.42, true)
	draw_arc(c, r * 0.62, PI * 0.15, PI * 0.85, 32, Color(0, 0, 0, 0.12), r * 0.42, true)
	draw_arc(c, r * 0.84, 0.0, TAU, 72, Color.WHITE, maxf(2.0, r * 0.075), true)
	# a dark hairline keeps light-coloured badges readable on light ice
	draw_arc(c, r - 0.75, 0.0, TAU, 72, Color(0, 0, 0, 0.35), 1.5, true)
	if font:
		var fs := int(s * 0.27)
		var w := font.get_string_size(code, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var asc := font.get_ascent(fs)
		var desc := font.get_descent(fs)
		var base := c.y + (asc - desc) / 2.0
		draw_string(font, Vector2(c.x - w / 2.0, base + maxf(1.0, s * 0.02)), code, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.3))
		draw_string(font, Vector2(c.x - w / 2.0, base), code, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
