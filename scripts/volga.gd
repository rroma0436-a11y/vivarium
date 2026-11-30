extends Node3D
## «Волга» Ніки (Meshy → volga.glb). Вперед — вісь +Z, ліворуч — +X, низ коліс на y=0.
## Колеса крутяться від пройденого шляху, передні повертають. Ніка сідає з лівого боку (водійські двері)
## і їде в салоні (всередині не видно); коли виходить — Волга лишається там, де стала.

const MODEL := "res://assets/models/volga.glb"
const DOOR := Vector3(1.35, 0.0, 0.3)             # де Ніка стоїть біля водійських дверей (система авто)
const WHEELBASE := 2.6
const R_FRONT := 0.37
const R_REAR := 0.39
const HALF_LEN := 2.2                             # від центру до бампера (для перевірки зіткнень носом і кормою)
const HALF_W := 0.9

var model: Node3D
var area: Area3D
var speed := 0.0
var steer := 0.0                                  # кут передніх коліс: плюс — ліворуч
var state := "parked"                             # parked / drive
var _wheels := {}
var _spins := {}
var _spin_f := 0.0
var _spin_r := 0.0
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
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visibility_range_end = 260.0
	area = Util.pick_area("volga", Vector3(1.9, 1.7, 4.5), Vector3(0, 0.85, 0))
	add_child(area)
	_make_engine()
	return true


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


func ride_anim(v: float, steer_to: float, dt: float) -> void:
	speed = v
	steer = move_toward(steer, clampf(steer_to, -0.55, 0.55), dt * 2.5)


func _process(delta: float) -> void:
	if model == null:
		return
	_spin_f = fposmod(_spin_f + speed * delta / R_FRONT, TAU)
	_spin_r = fposmod(_spin_r + speed * delta / R_REAR, TAU)
	for k in _spins:
		var s: Node3D = _spins[k]
		if s:
			s.rotation.x = _spin_f if String(k).begins_with("F") else _spin_r
	for k in ["FL", "FR"]:
		var w: Node3D = _wheels.get(k)
		if w:
			w.rotation.y = steer
	# кузов трохи гойдається на ходу й хилиться в поворотах
	var lean := -steer * clampf(absf(speed) / 12.0, 0.0, 1.0) * 0.06
	model.rotation.z = lerpf(model.rotation.z, lean, 1.0 - exp(-delta * 5.0))
	_rpm = lerpf(_rpm, 0.2 + minf(absf(speed) / 15.0, 1.0) * 0.8, 1.0 - exp(-delta * 4.0))
	_engine_step()


func _make_engine() -> void:
	var g := AudioStreamGenerator.new()
	g.mix_rate = 22050.0
	g.buffer_length = 0.25
	_engine = AudioStreamPlayer3D.new()
	_engine.stream = g
	_engine.bus = "SFX"
	_engine.unit_size = 10.0
	_engine.max_distance = 140.0
	_engine.volume_db = -16.0
	add_child(_engine)


func _engine_step() -> void:
	if _gen == null:
		return
	# старий мотор: низьке бурчання, частота росте з оберами
	var f := 30.0 + _rpm * 85.0
	var n := _gen.get_frames_available()
	for i in n:
		_phase += f / 22050.0
		if _phase >= 1.0:
			_phase -= 1.0
		var s := (_phase * 2.0 - 1.0) * 0.26 + sin(_phase * TAU * 2.0) * 0.18 + (randf() * 2.0 - 1.0) * 0.04
		_gen.push_frame(Vector2(s, s) * 0.5)
