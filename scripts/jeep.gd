extends Node3D
## Джип Ніки (Blender → jeep.glb). Їздить будь-де. Колеса крутяться від пройденого шляху, передні повертають,
## кермо обертається. Вперед — вісь +Z, лівий бік — +X (водій сидить ліворуч).
## Ніка сидить у кабіні: SEAT_HIPS — стегна, FEET — ступні на педалях, руки — на ободі керма.

const MODEL := "res://assets/models/jeep.glb"
const S := 0.62                                  # масштаб моделі (у Blender джип 4,8 м; у грі — ~3 м, під зріст Ніки)
const R_WHEEL := 0.56 * S
const STEER_RATIO := 3.0                         # кермо крутиться в стільки разів більше за колеса
const WHEELBASE := 2.6 * S
const SEAT_HIPS := Vector3(0.28, 0.93, -0.34)    # стегна Ніки на сидінні
const FEET := [Vector3(0.35, 0.72, -0.05), Vector3(0.21, 0.72, -0.05)]   # ліва, права ступня
const CLIMB_FROM := Vector3(0.82, 0.0, -0.1)     # де стати на землі, щоб залізти (ліворуч, між колесами)
const RIM := Vector3(0.46, 0.91, -0.1)           # верхній край борту біля водійського місця
const SW_SHIFT := Vector3(0.0, 0.12, -0.22)      # кермо ближче до водія (одиниці моделі Blender: назад і трохи вгору)
const SW_R := 0.19                               # радіус керма в одиницях Blender (вузол керма не масштабується)

## Колір, шорсткість, металічність для матеріалів, що в glb втратили процедурні кольори.
const COLORS := {
	"Green": [Color(0.29, 0.37, 0.17), 0.4, 0.0],
	"DarkMetal": [Color(0.14, 0.14, 0.15), 0.45, 0.5],
	"Floor": [Color(0.2, 0.22, 0.13), 0.8, 0.0],
	"Khaki": [Color(0.68, 0.62, 0.42), 0.6, 0.0],
	"Tan": [Color(0.82, 0.7, 0.5), 0.55, 0.0],
	"Seat": [Color(0.36, 0.4, 0.22), 0.7, 0.0],
	"SeatDark": [Color(0.3, 0.33, 0.18), 0.7, 0.0],
	"Rim": [Color(0.6, 0.55, 0.42), 0.4, 0.3],
	"Rubber": [Color(0.08, 0.08, 0.08), 0.85, 0.0],
}

var model: Node3D
var area: Area3D
var speed := 0.0
var steer := 0.0                                 # кут передніх коліс: плюс — ліворуч
var state := "parked"                            # parked / drive
var _wheels := {}                                # "FL" → вузол повороту
var _wheel_rest := {}
var _spins := {}                                 # "FL" → вузол обертання
var _spin := 0.0
var eye: Node3D                                  # очі водія — звідси вид із кабіни
var _sw: Node3D                                  # кермо (SteerSpin)
var _sw_rest := Basis.IDENTITY
var _engine: AudioStreamPlayer3D
var _gen: AudioStreamGeneratorPlayback
var _phase := 0.0
var _rpm := 0.0


func setup() -> bool:
	if not ResourceLoader.exists(MODEL):
		return false
	model = load(MODEL).instantiate()
	model.scale = Vector3.ONE * S
	add_child(model)
	for k in ["FL", "FR", "RL", "RR"]:
		_wheels[k] = model.find_child("Wheel" + k, true, false)
		_spins[k] = model.find_child("Spin" + k, true, false)
		if _wheels[k]:
			_wheel_rest[k] = (_wheels[k] as Node3D).basis
	var sa := model.find_child("SteerAssy", true, false) as Node3D
	if sa:
		sa.position += SW_SHIFT                    # разом із колонкою; руки беруться за _sw, тож їдуть услід
	_sw = model.find_child("SteerSpin", true, false)
	if _sw:
		_sw_rest = _sw.basis
	_tune_materials()
	eye = Node3D.new()
	eye.name = "Eye"
	eye.position = Vector3(0.28, 1.42, -0.3)
	add_child(eye)
	area = Util.pick_area("jeep", Vector3(1.7, 1.4, 3.1), Vector3(0, 0.7, 0))
	add_child(area)
	_make_engine()
	return true


func _tune_materials() -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		if inst.mesh == null:
			continue
		for i in inst.mesh.get_surface_count():
			var mt := inst.mesh.surface_get_material(i)
			if mt == null:
				continue
			if mt.resource_name.contains("Glass"):
				inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var c = COLORS.get(mt.resource_name)
			if c != null and mt is StandardMaterial3D:
				var nm := (mt as StandardMaterial3D).duplicate() as StandardMaterial3D
				nm.albedo_color = c[0]
				nm.roughness = c[1]
				nm.metallic = c[2]
				inst.set_surface_override_material(i, nm)


func grip_global(left: bool) -> Vector3:
	## Де тримається кисть на ободі керма (крутиться разом з кермом). Локальний +X вузла керма дивиться праворуч.
	if _sw == null:
		return to_global(Vector3(0.28, 1.05, 0.07))
	return _sw.to_global(Vector3(-SW_R if left else SW_R, 0.0, 0.0))


func eye_basis() -> Basis:
	## Куди дивиться водій: камера дивиться вздовж −Z, а джип їде вздовж +Z.
	return global_transform.basis.orthonormalized() * Basis(Vector3.UP, PI)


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
	_spin = fposmod(_spin + speed * delta / R_WHEEL, TAU)
	for k in _spins:
		var s: Node3D = _spins[k]
		if s:
			s.basis = Basis(Vector3.RIGHT, -_spin)          # вузли колеса в моделі розвернуті на 180° — тому мінус
	for k in ["FL", "FR"]:
		var w: Node3D = _wheels.get(k)
		if w:
			w.basis = (_wheel_rest[k] as Basis) * Basis(Vector3.UP, steer)
	if _sw:
		_sw.basis = _sw_rest * Basis(Vector3.UP, steer * STEER_RATIO)
	_rpm = lerpf(_rpm, 0.25 + minf(absf(speed) / 9.0, 1.0) * 0.75, 1.0 - exp(-delta * 4.0))
	_engine_step()


func _make_engine() -> void:
	var g := AudioStreamGenerator.new()
	g.mix_rate = 22050.0
	g.buffer_length = 0.25
	_engine = AudioStreamPlayer3D.new()
	_engine.stream = g
	_engine.bus = "SFX"
	_engine.unit_size = 10.0
	_engine.max_distance = 120.0
	_engine.volume_db = -16.0
	add_child(_engine)


func _engine_step() -> void:
	if _gen == null:
		return
	# рев мотора: зубчаста хвиля, частота росте з оберами
	var f := 38.0 + _rpm * 120.0
	var n := _gen.get_frames_available()
	for i in n:
		_phase += f / 22050.0
		if _phase >= 1.0:
			_phase -= 1.0
		var s := (_phase * 2.0 - 1.0) * 0.28 + sin(_phase * TAU * 2.0) * 0.16 + (randf() * 2.0 - 1.0) * 0.05
		_gen.push_frame(Vector2(s, s) * 0.5)
