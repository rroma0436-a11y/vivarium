extends Control
## Панель гелікоптера (поверх звичайного flight_pad: ліворуч джойстик, праворуч «▲▼», «Злізти», «Меню»).
## Тут — лише невеликі прилади знизу посередині (висота, швидкість, оберти гвинта) і кнопка «Вид» (з кабіни / ззовні).
## Прилади півпрозорі й маленькі, щоб не закривати екран; відкрите меню чи діалог ховає все (suspended).

signal view_pressed

var alt := 0.0                         # м над землею
var spd := 0.0                         # км/год
var rpm := 0.0                         # 0…1
var fpv_on := false
var suspended := false

var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = load("res://assets/fonts/DejaVuSans-Bold.ttf")
	visible = false


func _view_rect() -> Rect2:
	return Rect2(15, size.y - 420, 200, 70)             # над лівим джойстиком


func _panel_rect() -> Rect2:
	return Rect2(size.x * 0.5 - 150.0, size.y - 96.0, 300.0, 70.0)


func set_suspended(on: bool) -> void:
	if on == suspended:
		return
	suspended = on
	queue_redraw()


func reset() -> void:
	alt = 0.0
	spd = 0.0
	rpm = 0.0
	queue_redraw()


func _input(e: InputEvent) -> void:
	if not visible or suspended:
		return
	if e is InputEventScreenTouch and e.pressed:
		var p: Vector2 = make_input_local(e).position
		if _view_rect().grow(8).has_point(p):
			var au = get_node_or_null("/root/Main/Audio")
			if au:
				au.play("click", -6.0)
			view_pressed.emit()
			get_viewport().set_input_as_handled()


func _text(r: Rect2, t: String, fs: int, col := Color(1, 1, 1, 0.95), al := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	draw_string(_font, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + fs * 0.35), t, al, r.size.x, fs, col)


func _draw() -> void:
	if suspended:
		return
	var vr := _view_rect()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.3, 0.55, 0.8, 0.9) if not fpv_on else Color(0.85, 0.5, 0.2, 0.92)
	sb.set_corner_radius_all(22)
	sb.shadow_color = Color(0.1, 0.05, 0.2, 0.25)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 3)
	draw_style_box(sb, vr)
	_text(vr, "Вид: " + ("кабіна" if fpv_on else "ззовні"), 24)
	# прилади
	var pr := _panel_rect()
	var pb := StyleBoxFlat.new()
	pb.bg_color = Color(0.08, 0.1, 0.14, 0.55)
	pb.set_corner_radius_all(18)
	pb.border_color = Color(1, 1, 1, 0.35)
	pb.set_border_width_all(2)
	draw_style_box(pb, pr)
	var w := pr.size.x / 3.0
	var items := [["ВИСОТА", "%d м" % int(round(alt))], ["ШВИДК.", "%d км/г" % int(round(spd))], ["ГВИНТ", "%d%%" % int(round(rpm * 100.0))]]
	for i in 3:
		var cr := Rect2(pr.position.x + w * i, pr.position.y + 6, w, 24)
		_text(cr, items[i][0], 15, Color(0.7, 0.85, 1.0, 0.9))
		var vr2 := Rect2(pr.position.x + w * i, pr.position.y + 28, w, 34)
		_text(vr2, items[i][1], 24, Color(0.55, 1.0, 0.65, 0.98) if i != 2 or rpm > 0.85 else Color(1.0, 0.8, 0.3, 0.98))
