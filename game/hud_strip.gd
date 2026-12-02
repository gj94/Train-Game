extends Control
## The driver's strip: speed against its limit, the handle, and the next signal,
## read at a glance. Drawn directly so that the figures stay crisp and never
## reflow as they change. Presentation only: it is handed the same dictionary the
## HUD has always been given.
const Look := preload("res://game/menu_theme.gd")
const WIDTH := 596.0
const HEIGHT := 92.0
const NOTE_HEIGHT := 28.0
var state := {}
var note := ""            # the line about the route ahead: gradient, next limit, platform side
var _pulse := 0.0

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(WIDTH, HEIGHT)

var _mark := ""

func show_state(s: Dictionary, route_note: String) -> void:
	state = s
	note = route_note
	# It is handed the state every frame; it is redrawn only when what it shows changes.
	var next: Dictionary = s.get("next_signal", {})
	var far: float = float(next.get("distance", -1.0))
	var mark := "%d|%d|%d|%s|%s|%s|%s|%d|%d|%s|%s|%d|%s" % [roundi(float(s.speed) * 3.6), roundi(float(s.limit) * 3.6), roundi(float(s.controller) * 100),
		s.get("emergency", false), s.train_id, s.automatic, s.get("protection", true), int(s.get("next_aspect", 0)),
		roundi(far) if far < 2000.0 else roundi(far / 100.0) * 100, s.get("show_signal_aspect", true), s.get("boundary_exit", false),
		roundi(float(s.get("buffer", INF))) if float(s.get("buffer", INF)) < 500.0 else -1, note]
	if mark == _mark: return
	_mark = mark
	size = Vector2(WIDTH, HEIGHT + (NOTE_HEIGHT if not note.is_empty() else 0.0))
	queue_redraw()

func _process(delta: float) -> void:
	# Only an overspeed or an emergency animates; otherwise nothing is redrawn.
	if state.is_empty(): return
	if state.get("emergency", false) or float(state.get("speed", 0)) > float(state.get("limit", INF)) + 3.0 / 3.6:
		_pulse = fmod(_pulse + delta * 2.2, 1.0)
		queue_redraw()

func _text(position: Vector2, text: String, font: Font, font_size: int, color: Color) -> float:
	draw_string(font, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x

func _centred(centre: Vector2, text: String, font: Font, font_size: int, color: Color) -> void:
	var extent := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, centre + Vector2(-extent.x * .5, font.get_ascent(font_size) * .5 - font.get_descent(font_size) * .5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _pill(rect: Rect2, color: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color; box.set_corner_radius_all(int(rect.size.y * .5)); box.anti_aliasing = true
	draw_style_box(box, rect)

func _chip(position: Vector2, text: String, color: Color) -> float:
	var font := Look.font(600, 100, false, 1)
	var extent := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	var rect := Rect2(position, Vector2(extent.x + 18, 20))
	_pill(rect, Color(color.r, color.g, color.b, .17))
	draw_string(font, position + Vector2(9, 14.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, color)
	return rect.size.x

func _draw() -> void:
	if state.is_empty(): return
	draw_style_box(Look.glass(0, .86), Rect2(Vector2.ZERO, size))
	var figures := Look.figures(600)
	var caption := Look.font(600, 100, false, 2)
	var kmh := roundi(float(state.speed) * 3.6)
	var limit := roundi(float(state.limit) * 3.6)
	var over: bool = float(state.speed) > float(state.limit) + 3.0 / 3.6
	var emergency: bool = state.get("emergency", false)
	var alarm := Look.DANGER.lerp(Color.WHITE, .25 * (1.0 - absf(_pulse * 2.0 - 1.0)))

	# Speed, right-aligned in a three-figure column so 9 -> 10 -> 100 does not shift.
	var column := figures.get_string_size("000", HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x
	var speed_text := str(kmh)
	var speed_width := figures.get_string_size(speed_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x
	draw_string(figures, Vector2(22 + column - speed_width, 64), speed_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 56, alarm if over else Look.TEXT)
	_text(Vector2(22 + column + 8, 64), "km/h", Look.font(500), 14, Look.MUTED)

	# The limit, as the board beside the line: black on yellow.
	var board := Vector2(22 + column + 78, 44)
	if over: draw_arc(board, 29, 0, TAU, 48, alarm, 3.0, true)
	draw_circle(board, 24, Look.NAMEBOARD)
	draw_arc(board, 24, 0, TAU, 48, Color(0, 0, 0, .35), 1.5, true)
	_centred(board, str(limit), figures, 21 if limit < 100 else 18, Look.NAMEBOARD_INK)
	var x := board.x + 44
	draw_line(Vector2(x, 20), Vector2(x, 72), Color(1, 1, 1, .08), 1.0)

	# The handle: brake to the left of centre, power to the right.
	x += 18
	var controller := float(state.controller)
	var handle := "COAST"
	var handle_color := Look.MUTED
	if emergency: handle = "EMERGENCY BRAKE"; handle_color = alarm
	elif controller > .001: handle = "POWER  %d%%" % roundi(controller * 100); handle_color = Look.ACCENT
	elif controller < -.001: handle = "BRAKE  %d%%" % roundi(-controller * 100); handle_color = Look.GOLD
	_text(Vector2(x, 32), handle, caption, 12, handle_color)
	var bar := Rect2(x, 42, 168, 8)
	_pill(bar, Color(1, 1, 1, .10))
	var centre := bar.position.x + bar.size.x * .5
	if emergency: _pill(bar, alarm)
	elif controller > .001: _pill(Rect2(centre, bar.position.y, bar.size.x * .5 * clampf(controller, 0, 1), bar.size.y), Look.ACCENT)
	elif controller < -.001:
		var width := bar.size.x * .5 * clampf(-controller, 0, 1)
		_pill(Rect2(centre - width, bar.position.y, width, bar.size.y), Look.GOLD)
	draw_line(Vector2(centre, bar.position.y - 3), Vector2(centre, bar.end.y + 3), Color(1, 1, 1, .45), 1.5)
	var chip_x := x
	chip_x += _chip(Vector2(chip_x, 58), str(state.train_id), Look.TEXT) + 6
	chip_x += _chip(Vector2(chip_x, 58), "AI DRIVING" if state.automatic else "MANUAL", Look.MUTED if state.automatic else Look.ACCENT) + 6
	if not state.get("protection", true): _chip(Vector2(chip_x, 58), "PROTECTION OFF", Look.GOLD)
	x += bar.size.x + 18
	draw_line(Vector2(x, 20), Vector2(x, 72), Color(1, 1, 1, .08), 1.0)

	# The next signal: its lamp, and how far.
	x += 18
	var next: Dictionary = state.get("next_signal", {})
	_text(Vector2(x, 32), "NEXT SIGNAL", caption, 12, Look.MUTED)
	if next.is_empty():
		var beyond: bool = state.get("boundary_exit", false)
		_text(Vector2(x, 60), "Beyond the map" if beyond else "None ahead", Look.font(500), 16, Look.MUTED)
	else:
		var lamp := Vector2(x + 9, 54)
		var colours := [Look.DANGER, Look.GOLD, Look.PROCEED]
		var lit: Color = colours[clampi(int(state.get("next_aspect", 0)), 0, 2)] if state.get("show_signal_aspect", true) else Look.FAINT
		draw_circle(lamp, 14, Color(lit.r, lit.g, lit.b, .16))
		draw_circle(lamp, 8, lit)
		draw_arc(lamp, 8, 0, TAU, 32, Color(0, 0, 0, .3), 1.0, true)
		var distance := roundi(float(next.distance))
		var shown := "%d m" % distance if distance < 2000 else "%.1f km" % (distance / 1000.0)
		_text(Vector2(x + 28, 62), shown, figures, 24, Look.TEXT)
	if float(state.get("buffer", INF)) < 500.0:
		_text(Vector2(x, 80), "Buffer %d m" % roundi(float(state.buffer)), Look.font(600), 12, Look.GOLD)

	if not note.is_empty():
		draw_line(Vector2(16, HEIGHT), Vector2(size.x - 16, HEIGHT), Color(1, 1, 1, .07), 1.0)
		draw_string(Look.font(400), Vector2(22, HEIGHT + 19), note, HORIZONTAL_ALIGNMENT_LEFT, size.x - 44, 14, Look.MUTED)
