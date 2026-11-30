extends Control
## Керування екскаватором (кілька пальців одночасно). Ліворуч — звичайний джойстик їзди (flight_pad).
## Праворуч: джойстик «кабіна й стріла» (вбік — кабіна повертається, вгору/вниз — стріла), чотири кнопки
## (рукоять та ківш — тримати), посередині «Копати» (само) і «Вид» (з кабіни / ззовні).

signal dig_pressed
signal view_pressed

var swing := 0.0
var boom := 0.0
var arm := 0.0
var bucket := 0.0
var dig_on := false
var fpv_on := false
var suspended := false

var _joy_touch := -1
var _btn := [-1, -1, -1, -1]
var _font: Font
const JOY_R := 105.0
const KNOB_R := 44.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = load("res://assets/fonts/DejaVuSans-Bold.ttf")
	visible = false


func _joy_c() -> Vector2:
	return Vector2(size.x - 170, size.y - 170)


func _btn_rect(k: int) -> Rect2:
	# 0 рукоять вперед, 1 рукоять до себе, 2 ківш висипати, 3 ківш загрібати
	var col := k / 2
	var row := k % 2
	return Rect2(size.x - 560 + col * 104, size.y - 270 + row * 104, 96, 96)


func _dig_rect() -> Rect2:
	if fpv_on:
		return Rect2(size.x * 0.5 - 65, size.y - 202, 130, 58)
	return Rect2(size.x * 0.5 - 95, size.y - 350, 190, 90)


func _view_rect() -> Rect2:
	if fpv_on:
		return Rect2(size.x * 0.5 - 65, size.y - 266, 130, 58)
	return Rect2(size.x * 0.5 - 95, size.y - 460, 190, 90)


func set_suspended(on: bool) -> void:
	if on == suspended:
		return
	suspended = on
	reset()


func reset() -> void:
	swing = 0.0
	boom = 0.0
	arm = 0.0
	bucket = 0.0
	_joy_touch = -1
	_btn = [-1, -1, -1, -1]
	queue_redraw()


func _click() -> void:
	var au = get_node_or_null("/root/Main/Audio")
	if au:
		au.play("click", -6.0)


func _input(e: InputEvent) -> void:
	if not visible or suspended:
		return
	if not (e is InputEventScreenTouch or e is InputEventScreenDrag):
		return
	var p: Vector2 = make_input_local(e).position
	var idx: int = e.index
	var used := false
	if e is InputEventScreenTouch:
		if e.pressed:
			if p.distance_to(_joy_c()) < JOY_R * 1.5 and _joy_touch < 0:
				_joy_touch = idx
				_set_joy(p)
				used = true
			elif _dig_rect().grow(8).has_point(p):
				_click()
				dig_pressed.emit()
				used = true
			elif _view_rect().grow(8).has_point(p):
				_click()
				view_pressed.emit()
				used = true
			else:
				for k in 4:
					if _btn_rect(k).grow(8).has_point(p):
						_btn[k] = idx
						used = true
						break
		else:
			if idx == _joy_touch:
				_joy_touch = -1
				swing = 0.0
				boom = 0.0
				used = true
			for k in 4:
				if _btn[k] == idx:
					_btn[k] = -1
					used = true
	elif e is InputEventScreenDrag:
		if idx == _joy_touch:
			_set_joy(p)
			used = true
		elif _btn.has(idx):
			used = true
	arm = (1.0 if _btn[0] >= 0 else 0.0) - (1.0 if _btn[1] >= 0 else 0.0)
	bucket = (1.0 if _btn[2] >= 0 else 0.0) - (1.0 if _btn[3] >= 0 else 0.0)
	if used:
		get_viewport().set_input_as_handled()
		queue_redraw()


func _set_joy(p: Vector2) -> void:
	var d := (p - _joy_c()) / JOY_R
	if d.length() > 1.0:
		d = d.normalized()
	swing = d.x
	boom = -d.y


func _text(r: Rect2, t: String, fs: int, col := Color(1, 1, 1, 0.95)) -> void:
	draw_string(_font, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + fs * 0.35), t, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, col)


func _draw() -> void:
	if suspended:
		return
	var c := _joy_c()
	draw_circle(c, JOY_R, Color(1, 0.85, 0.3, 0.22))
	draw_arc(c, JOY_R, 0, TAU, 48, Color(1, 0.85, 0.3, 0.8), 4.0, true)
	draw_circle(c + Vector2(swing, -boom) * (JOY_R - KNOB_R * 0.4), KNOB_R, Color(1, 0.85, 0.3, 0.7))
	_text(Rect2(c.x - 90, c.y - JOY_R - 34, 180, 24), "Кабіна · стріла", 20)
	_text(Rect2(size.x - 560, size.y - 305, 96, 28), "Рукоять", 20)
	_text(Rect2(size.x - 456, size.y - 305, 96, 28), "Ківш", 20)
	var labels := ["▲", "▼", "▲", "▼"]
	for k in 4:
		var r := _btn_rect(k)
		var on: bool = _btn[k] >= 0
		draw_rect(r, Color(1, 0.85, 0.3, 0.7 if on else 0.28), true)
		draw_rect(r, Color(1, 1, 1, 0.8), false, 3.0)
		_text(r, labels[k], 40, Color(0.2, 0.15, 0.05, 1) if on else Color(1, 1, 1, 0.95))
	var dr := _dig_rect()
	draw_rect(dr, Color(0.85, 0.5, 0.15, (0.85 if dig_on else 0.4) * (0.6 if fpv_on else 1.0)), true)
	draw_rect(dr, Color(1, 1, 1, 0.8), false, 3.0)
	_text(dr, "Стоп" if dig_on else "Копати", 22 if fpv_on else 30)
	var vr := _view_rect()
	draw_rect(vr, Color(0.3, 0.55, 0.8, 0.5 if fpv_on else 0.4), true)
	draw_rect(vr, Color(1, 1, 1, 0.8), false, 3.0)
	_text(vr, "Вид: кабіна" if fpv_on else "Вид: ззовні", 19 if fpv_on else 26)
