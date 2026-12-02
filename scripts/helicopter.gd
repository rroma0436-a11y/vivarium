extends Node3D
## Гелікоптер (helicopter.glb з Blender, світло-блакитний). Стоїть на майданчику біля ангара.
## Ніка заходить крізь ліві двері пілота, сідає в червоне крісло й летить: джойстик — вперед/назад і поворот,
## «▲▼» — злетіти/сісти по вертикалі. Ротори крутяться, двері відчиняються, вид можна перемкнути «з кабіни».
## Усі точки в системі гелікоптера (вперед +Z, ліворуч +X); hb() переводить координати з Blender.

const S := 0.75                         # у скільки разів модель менша за Blender (кабіна під зріст Ніки)
const MAX_FWD := 16.0
const MAX_BACK := 4.0
const MAX_UP := 5.5
const MAX_ALT := 90.0
const LIMIT := 215.0
const BLENDER_FLOOR := -2.02            # низ полозів у Blender (z)

var joy := Vector2.ZERO
var climb := 0.0
var controlled := false                 # Ніка за кермом: джойстик і «▲▼» керують польотом
var engine_on := false
var autoland := false                   # лишили без пілота в повітрі — сам сідає вертикально
var speed := 0.0
var yaw_rate := 0.0
var vy := 0.0
var rotor_k := 0.0                      # 0 — стоять, 1 — повні оберти

var model: Node3D
var tilt: Node3D
var eye: Node3D
var body: StaticBody3D
var area: Area3D
var home := Vector3.ZERO

var _main: Node3D
var _tail: Node3D
var _doors := {}                        # ім'я → [вузол, знак кута, k, бажане k]
var _door_spd := 1.6
var _engine: AudioStreamPlayer3D
var _gen: AudioStreamGeneratorPlayback
var _ph := 0.0
var _ph2 := 0.0
var _nz := 0.0
var _wall_said := false
var cabin := false:                     # вид з кабіни: двигуна майже не чути, рама лобового скла прихована
	set(v):
		cabin = v
		if _frame:
			_frame.visible = not v
var _frame: Node3D
var _pitch_t := 0.0                     # бажаний нахил носом (рад): + униз
var _roll_t := 0.0                      # бажаний крен (рад): + управо


func hb(bx: float, by: float, bz: float) -> Vector3:
	## Точка з Blender (x вправо, y вперед, z вгору) → система гелікоптера.
	return Vector3(-bx * S, (bz - BLENDER_FLOOR) * S, by * S)


func setup() -> bool:
	if not ResourceLoader.exists("res://assets/models/helicopter.glb"):
		return false
	tilt = Node3D.new()
	tilt.name = "Tilt"
	add_child(tilt)
	model = Node3D.new()
	model.name = "Model"
	model.rotation.y = PI                          # ніс моделі (−Z у glTF) → уперед (+Z)
	model.scale = Vector3.ONE * S
	model.position = Vector3(0, -BLENDER_FLOOR * S, 0)
	tilt.add_child(model)
	model.add_child(load("res://assets/models/helicopter.glb").instantiate())
	for n in model.find_children("*", "Node3D", true, false):
		var nm := String(n.name)
		if nm == "MainRotor":
			_main = n
		elif nm == "TailRotor":
			_tail = n
		elif nm.begins_with("Door_"):
			_doors[nm] = [n, 1.0 if nm == "Door_Front" else -1.0, 0.0, 0.0]
	if _main == null or _tail == null or not _doors.has("Door_Pilot"):
		push_warning("helicopter.glb: немає опорних вузлів")
		return false
	_frame = model.find_child("CanopyFrame", true, false) as Node3D
	var ck := model.find_child("Cockpit", true, false) as Node3D
	if ck:
		# менша й нижча приладова панель — краще видно землю з кабіни (масштаб відносно точки перед пілотом, система glTF)
		var piv := Vector3(0.0, -0.69, -1.5)
		var sc := Vector3(0.85, 0.5, 0.75)
		ck.scale = sc
		ck.position = piv * (Vector3.ONE - sc)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visibility_range_end = 300.0
	eye = Node3D.new()
	eye.name = "Eye"
	eye.position = hb(-0.5, 0.72, 0.42)
	tilt.add_child(eye)
	body = StaticBody3D.new()
	body.collision_layer = 1 << 17
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.9, 1.7, 3.2)
	cs.shape = bx
	cs.position = Vector3(0, 1.2, -0.2)
	body.add_child(cs)
	add_child(body)
	area = Util.pick_area("heli", Vector3(2.4, 2.6, 4.2), Vector3(0, 1.4, -0.4))
	add_child(area)
	add_child(Util.blob_shadow(2.6, 0.3))
	_make_engine_sound()
	return true


static func build_pad(parent: Node3D, pos: Vector3, yaw: float) -> void:
	## Майданчик: бетонне коло з жовтим кільцем і великою літерою H.
	var pad := Node3D.new()
	pad.name = "HeliPad"
	pad.position = pos
	pad.rotation.y = yaw
	parent.add_child(pad)
	var conc := Util.mat(Color(0.5, 0.51, 0.52), 0.95)
	var yel := Util.mat(Color(0.96, 0.8, 0.12), 0.8)
	var wht := Util.mat(Color(0.95, 0.95, 0.92), 0.8)
	pad.add_child(Util.cyl(5.2, 5.2, 0.06, conc, Vector3(0, 0.03, 0)))
	pad.add_child(Util.cyl(4.6, 4.6, 0.075, yel, Vector3(0, 0.035, 0)))
	pad.add_child(Util.cyl(4.35, 4.35, 0.085, conc, Vector3(0, 0.04, 0)))
	pad.add_child(Util.box(Vector3(0.5, 0.09, 3.0), wht, Vector3(-0.9, 0.045, 0)))
	pad.add_child(Util.box(Vector3(0.5, 0.09, 3.0), wht, Vector3(0.9, 0.045, 0)))
	pad.add_child(Util.box(Vector3(1.9, 0.09, 0.5), wht, Vector3(0, 0.045, 0)))
	for e in pad.get_children():
		(e as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ------------------------------------------------------------------ точки для Ніки
func stand_local() -> Vector3:
	return Vector3(1.85, 0, 0.55)                  # де вона стає перед дверима пілота


func seat_local() -> Vector3:
	return hb(-0.5, 0.62, -0.2)


func seat_global() -> Vector3:
	return tilt.to_global(seat_local())


func foot_local(i: int) -> Vector3:
	return hb(-0.36 if i == 0 else -0.64, 1.12, -0.66) + Vector3(0, 0.06, 0)


func foot_global(i: int) -> Vector3:
	return tilt.to_global(foot_local(i))


func hand_local(left: bool) -> Vector3:
	return hb(-0.84, 0.5, -0.32) if left else hb(-0.5, 0.95, -0.14)


func hand_global(left: bool) -> Vector3:
	return tilt.to_global(hand_local(left))


func eye_node() -> Node3D:
	return eye


func eye_basis() -> Basis:
	return tilt.global_transform.basis.orthonormalized() * Basis(Vector3.UP, PI)      # камера дивиться вздовж −Z, а гелікоптер — уздовж +Z


func altitude() -> float:
	return global_position.y - Util.bridge_y(global_position)


func on_ground() -> bool:
	return altitude() < 0.25


func solid(on: bool) -> void:
	if body:
		body.collision_layer = (1 << 17) if on else 0


func nika_begin() -> void:
	engine_on = true
	autoland = false


func nika_end() -> void:
	controlled = false
	joy = Vector2.ZERO
	climb = 0.0
	if on_ground():
		engine_on = false
		solid(true)
	else:
		autoland = true                            # у повітрі не лишаємо — сам обережно сяде


func ride_anim(_v: float, _t: float, _dt: float) -> void:
	pass                                           # (щоб головний скрипт міг викликати як у решти транспорту)


# ------------------------------------------------------------------ двері
func open_door(on: bool, spd := 1.6) -> void:
	_door_spd = spd
	(_doors["Door_Pilot"] as Array)[3] = 1.0 if on else 0.0


func open_all(on: bool) -> void:
	for k in _doors:
		(_doors[k] as Array)[3] = 1.0 if on else 0.0


func doors_open() -> bool:
	for k in _doors:
		if float((_doors[k] as Array)[3]) > 0.5 and k != "Door_Pilot":
			return true
	return false


# ------------------------------------------------------------------ політ
func _process(delta: float) -> void:
	for k in _doors:
		var d: Array = _doors[k]
		if absf(float(d[2]) - float(d[3])) > 0.001:
			d[2] = move_toward(float(d[2]), float(d[3]), delta * _door_spd)
			var e: float = float(d[2]) * float(d[2]) * (3.0 - 2.0 * float(d[2]))
			(d[0] as Node3D).rotation.y = float(d[1]) * deg_to_rad(72.0) * e
	rotor_k = move_toward(rotor_k, 1.0 if engine_on else 0.0, delta / (4.0 if engine_on else 7.0))
	if rotor_k > 0.0:
		_main.rotate_object_local(Vector3.UP, 26.0 * rotor_k * delta)
		_tail.rotate_object_local(Vector3.RIGHT, 70.0 * rotor_k * delta)
	_engine_step(delta)
	if engine_on and (controlled or autoland):
		_fly(delta)
	elif speed != 0.0 or vy != 0.0 or yaw_rate != 0.0:
		speed = move_toward(speed, 0.0, delta * 6.0)
		vy = 0.0
		yaw_rate = 0.0
		_pitch_t = 0.0
		_roll_t = 0.0
		_settle(delta)


func _fly(delta: float) -> void:
	var gp := global_position
	var alt := altitude()
	var spooled := rotor_k > 0.85
	var j := joy if (controlled and spooled) else Vector2.ZERO
	var cl := climb if (controlled and spooled) else 0.0
	var want_f := j.y * (MAX_FWD if j.y > 0.0 else MAX_BACK) if alt > 0.4 else 0.0
	var low: float = preload("res://scripts/plane.gd").min_y(gp)
	if alt < low:
		want_f = clampf(want_f, -2.0, 2.0)         # низько (дерева, будинки) — лише повільно, ніби чіпляючись за землю
	var want_vy := cl * MAX_UP
	if autoland:
		want_f = 0.0
		want_vy = -clampf(alt * 0.8, 0.8, 3.0)
	var want_yaw := -j.x * 1.1 if spooled else 0.0
	speed = lerpf(speed, want_f, 1.0 - exp(-delta * 1.0))
	yaw_rate = lerpf(yaw_rate, want_yaw, 1.0 - exp(-delta * 3.0))
	vy = lerpf(vy, want_vy, 1.0 - exp(-delta * 2.5))
	if alt <= 0.05 and vy < 0.0:
		vy = 0.0
	rotation.y = wrapf(rotation.y + yaw_rate * delta, -PI, PI)
	var f := Vector3(sin(rotation.y), 0, cos(rotation.y))
	var p := gp + f * speed * delta
	p.y += vy * delta
	var flat := Vector2(p.x, p.z)
	var lim := LIMIT + 50.0 * clampf(-flat.x / maxf(flat.length(), 0.001), 0.0, 1.0)
	if flat.length() > lim:
		flat = flat.normalized() * lim
		p.x = flat.x
		p.z = flat.y
		speed = minf(speed, 0.0)
		if not _wall_said:
			_wall_said = true
			var m = get_node_or_null("/root/Main")
			if m and m.hud:
				m.hud.toast("Далі туман — повертай!", 2.5)
	elif flat.length() < lim - 30.0:
		_wall_said = false
	var g := Util.bridge_y(p)
	if p.y <= g:
		p.y = g
		vy = maxf(vy, 0.0)
	p.y = minf(p.y, g + MAX_ALT)
	global_position = p
	if autoland and p.y - g < 0.06:
		autoland = false
		engine_on = false
		solid(true)
	var air := alt > 0.4 and spooled
	_pitch_t = clampf(j.y, -1.0, 1.0) * (0.2 if j.y > 0.0 else 0.14) if air else 0.0
	_roll_t = clampf(j.x, -1.0, 1.0) * 0.3 if air else 0.0
	_settle(delta)


func _settle(delta: float) -> void:
	## Нахил корпуса за джойстиком: уперед — носом униз, назад — носом угору, вправо/вліво — крен у той самий бік.
	var k := 1.0 - exp(-delta * 4.0)
	tilt.rotation.x = lerpf(tilt.rotation.x, _pitch_t, k)
	tilt.rotation.z = lerpf(tilt.rotation.z, _roll_t, k)


# ------------------------------------------------------------------ звук: «вуп-вуп-вуп» лопатей
func _make_engine_sound() -> void:
	var g := AudioStreamGenerator.new()
	g.mix_rate = 22050.0
	g.buffer_length = 0.25
	_engine = AudioStreamPlayer3D.new()
	_engine.stream = g
	_engine.bus = "SFX"
	_engine.unit_size = 25.0
	_engine.max_distance = 220.0
	_engine.volume_db = -4.0
	add_child(_engine)


func _engine_step(_delta: float) -> void:
	if _engine == null:
		return
	var on := rotor_k > 0.02
	_engine.volume_db = lerpf(_engine.volume_db, -38.0 if cabin else -4.0, 1.0 - exp(-_delta * 6.0))
	if on and not _engine.playing:
		_engine.play()
		_gen = _engine.get_stream_playback()
	elif not on and _engine.playing:
		_engine.stop()
		_gen = null
	if _gen == null:
		return
	var n := _gen.get_frames_available()
	var chop_hz := 3.0 + 13.0 * rotor_k
	var whine := 160.0 + 260.0 * rotor_k
	var amp := 0.12 + 0.5 * rotor_k
	for i in n:
		_ph = fmod(_ph + chop_hz / 22050.0, 1.0)
		_ph2 = fmod(_ph2 + whine / 22050.0, 1.0)
		_nz = lerpf(_nz, randf() * 2.0 - 1.0, 0.12)
		var chop := pow(0.5 + 0.5 * sin(_ph * TAU), 3.0)
		var s := (_nz * 0.9 * chop + sin(_ph2 * TAU) * 0.05 * rotor_k) * amp
		_gen.push_frame(Vector2(s, s))
