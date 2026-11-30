extends Node3D
## Гоночне авто (Meshy → race_car.glb). Колеса крутяться від пройденого шляху, передні повертають,
## кермо (зроблене кодом) обертається. Вперед — вісь +Z, лівий бік — +X.
## Ніка сидить у кокпіті: SEAT_HIPS — стегна, FEET — ступні на педалях, руки — на ободі керма.

const MODEL := "res://assets/models/race_car.glb"
const SEAT_HIPS := Vector3(0.0, 0.41, -0.24)
const FEET := [Vector3(0.07, 0.40, 0.12), Vector3(-0.07, 0.40, 0.12)]    # ліва, права ступня
const WHEEL_R := 0.28
const WHEELBASE := 1.24
const SW_C := Vector3(0.0, 0.80, 0.05)           # центр керма
const SW_R := 0.11                               # радіус обода
const SW_TILT := 0.62                            # нахил площини керма від вертикалі (рад)
const STEER_RATIO := 3.0                         # кермо крутиться в стільки разів більше за колеса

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


func setup() -> bool:
	if not ResourceLoader.exists(MODEL):
		return false
	model = load(MODEL).instantiate()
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
	_sw_n = Vector3(0, cos(SW_TILT), -sin(SW_TILT)).normalized()
	_sw = Node3D.new()
	_sw.position = SW_C
	_sw.basis = Basis(Quaternion(Vector3.UP, _sw_n))
	add_child(_sw)
	var wood := Util.mat(Color(0.32, 0.2, 0.1), 0.6)
	var metal := Util.mat(Color(0.7, 0.7, 0.72), 0.35)
	_rim = Node3D.new()
	_sw.add_child(_rim)
	var torus := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = SW_R - 0.014
	tm.outer_radius = SW_R + 0.014
	tm.rings = 24
	tm.ring_segments = 8
	torus.mesh = tm
	torus.material_override = wood
	torus.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rim.add_child(torus)
	for ang in [0.0, PI / 2.0]:
		var sp := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(SW_R * 2.0, 0.01, 0.014)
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
	var p := Vector3(SW_R if left else -SW_R, 0.0, 0.0).rotated(Vector3.UP, a)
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
	_spin = fposmod(_spin + speed * delta / WHEEL_R, TAU)
	for k in _spins:
		var s: Node3D = _spins[k]
		if s:
			s.rotation.x = _spin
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
