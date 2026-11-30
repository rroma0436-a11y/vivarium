extends Node3D
## Гоночне авто (Meshy → race_car.glb). Колеса крутяться від пройденого шляху, передні повертають,
## кермо (зроблене кодом) обертається. Вперед — вісь +Z, лівий бік — +X.
## Ніка сидить у кокпіті: SEAT_HIPS — стегна, FEET — ступні на педалях, руки — на ободі керма.

## Два авто. seat/feet/sw_* — у системі авто (+Z вперед, +X ліворуч); *_k — множники швидкості, розгону й зчеплення.
const VARIANTS := {
	"silver": {"title": "Класичне сріблясте", "model": "res://assets/models/race_car.glb",
		"seat": Vector3(0.0, 0.41, -0.24), "feet": [Vector3(0.07, 0.40, 0.12), Vector3(-0.07, 0.40, 0.12)],
		"sw_c": Vector3(0.0, 0.80, 0.05), "sw_r": 0.11, "tilt": 0.62, "r_front": 0.28, "r_rear": 0.28,
		"speed_k": 1.0, "acc_k": 1.0, "grip_k": 1.0},
	"blue": {"title": "Блакитне з крилом", "model": "res://assets/models/race_car2.glb",
		"seat": Vector3(0.0, 0.43, -0.30), "feet": [Vector3(0.07, 0.40, 0.06), Vector3(-0.07, 0.40, 0.06)],
		"sw_c": Vector3(0.0, 0.86, -0.03), "sw_r": 0.11, "tilt": 1.0, "r_front": 0.33, "r_rear": 0.414,
		"speed_k": 1.08, "acc_k": 1.15, "grip_k": 1.15},
}
const STEER_RATIO := 3.0                         # кермо крутиться в стільки разів більше за колеса

var variant := "silver"
var SEAT_HIPS := Vector3(0.0, 0.41, -0.24)       # стегна Ніки
var FEET: Array = []                             # ліва, права ступня
var speed_k := 1.0
var acc_k := 1.0
var grip_k := 1.0
var _sw_c := Vector3.ZERO
var _sw_r := 0.11
var _sw_tilt := 0.62
var _r_front := 0.28
var _r_rear := 0.28
var _spin_f := 0.0

var model: Node3D
var area: Area3D
var speed := 0.0
var steer := 0.0                                 # кут передніх коліс: плюс — ліворуч
var state := "parked"                            # parked / drive
var _wheels := {}                                # "FL" → вузол повороту
var _spins := {}                                 # "FL" → вузол обертання
var _spin := 0.0
var _sw: Node3D                                  # вісь керма (нахилена)
var _rim: Node3D                                 # обід керма (крутиться навколо своєї осі)
var _sw_n := Vector3.UP
var _engine: AudioStreamPlayer3D
var _gen: AudioStreamGeneratorPlayback
var _phase := 0.0
var _rpm := 0.0


func setup(which := "silver") -> bool:
	var v: Dictionary = VARIANTS[which]
	if not ResourceLoader.exists(v["model"]):
		return false
	variant = which
	SEAT_HIPS = v["seat"]
	FEET = v["feet"]
	_sw_c = v["sw_c"]
	_sw_r = v["sw_r"]
	_sw_tilt = v["tilt"]
	_r_front = v["r_front"]
	_r_rear = v["r_rear"]
	speed_k = v["speed_k"]
	acc_k = v["acc_k"]
	grip_k = v["grip_k"]
	model = load(v["model"]).instantiate()
	add_child(model)
	for k in ["FL", "FR", "RL", "RR"]:
		_wheels[k] = model.find_child("Wheel" + k, true, false)
		_spins[k] = model.find_child("Spin" + k, true, false)
	_make_wheel()
	area = Util.pick_area("car", Vector3(1.8, 1.1, 2.6), Vector3(0, 0.55, 0))
	add_child(area)
	_make_engine()
	return true


func _make_wheel() -> void:
	## Кермо: тонкий обід, дві спиці й колонка. Вісь обода дивиться на водія (назад і вгору).
	_sw_n = Vector3(0, cos(_sw_tilt), -sin(_sw_tilt)).normalized()
	_sw = Node3D.new()
	_sw.position = _sw_c
	_sw.basis = Basis(Quaternion(Vector3.UP, _sw_n))
	add_child(_sw)
	var wood := Util.mat(Color(0.32, 0.2, 0.1), 0.6)
	var metal := Util.mat(Color(0.7, 0.7, 0.72), 0.35)
	_rim = Node3D.new()
	_sw.add_child(_rim)
	var torus := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = _sw_r - 0.014
	tm.outer_radius = _sw_r + 0.014
	tm.rings = 24
	tm.ring_segments = 8
	torus.mesh = tm
	torus.material_override = wood
	torus.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rim.add_child(torus)
	for ang in [0.0, PI / 2.0]:
		var sp := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(_sw_r * 2.0, 0.01, 0.014)
		sp.mesh = bm
		sp.material_override = metal
		sp.rotation.y = ang
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rim.add_child(sp)
	var col := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.013
	cm.bottom_radius = 0.013
	cm.height = 0.22
	col.mesh = cm
	col.material_override = metal
	col.position = Vector3(0, -0.11, 0)
	col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sw.add_child(col)


func grip_global(left: bool) -> Vector3:
	## Де тримається кисть: «за дев'ятою й третьою» на ободі, трохи ближче до водія. Кермо крутиться — руки їдуть разом з ним.
	var a := steer * STEER_RATIO
	var p := Vector3(_sw_r if left else -_sw_r, 0.0, 0.0).rotated(Vector3.UP, a)
	return _sw.to_global(p + Vector3(0, 0.02, 0))


func ride_anim(v: float, steer_to: float, dt: float) -> void:
	speed = v
	steer = move_toward(steer, clampf(steer_to, -0.5, 0.5), dt * 2.5)


func open_door(_on: bool, _spd := 1.6) -> void:
	pass


func solid(_on: bool) -> void:
	pass


func nika_begin() -> void:
	state = "drive"
	if _engine and not _engine.playing:
		_engine.play()
		_gen = _engine.get_stream_playback()


func nika_end() -> void:
	state = "parked"
	speed = 0.0
	steer = 0.0
	if _engine and _engine.playing:
		_engine.stop()
		_gen = null


func _process(delta: float) -> void:
	if model == null:
		return
	_spin_f = fposmod(_spin_f + speed * delta / _r_front, TAU)
	_spin = fposmod(_spin + speed * delta / _r_rear, TAU)
	for k in _spins:
		var s: Node3D = _spins[k]
		if s:
			s.rotation.x = _spin_f if String(k).begins_with("F") else _spin
	for k in ["FL", "FR"]:
		var w: Node3D = _wheels.get(k)
		if w:
			w.rotation.y = steer
	if _rim:
		_rim.rotation.y = steer * STEER_RATIO
	_rpm = lerpf(_rpm, 0.25 + minf(absf(speed) / 40.0, 1.0) * 0.75, 1.0 - exp(-delta * 4.0))
	_engine_step()


func _make_engine() -> void:
	var g := AudioStreamGenerator.new()
	g.mix_rate = 22050.0
	g.buffer_length = 0.25
	_engine = AudioStreamPlayer3D.new()
	_engine.stream = g
	_engine.bus = "SFX"
	_engine.unit_size = 10.0
	_engine.max_distance = 160.0
	_engine.volume_db = -14.0
	add_child(_engine)


func _engine_step() -> void:
	if _gen == null:
		return
	# рев мотора: зубчаста хвиля, частота росте з оберами
	var f := 38.0 + _rpm * 150.0
	var n := _gen.get_frames_available()
	for i in n:
		_phase += f / 22050.0
		if _phase >= 1.0:
			_phase -= 1.0
		var s := (_phase * 2.0 - 1.0) * 0.28 + sin(_phase * TAU * 2.0) * 0.16 + (randf() * 2.0 - 1.0) * 0.05
		_gen.push_frame(Vector2(s, s) * 0.55)
