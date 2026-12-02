extends Node3D
## Екскаватор (Екскаватор.blend → excavator.glb), на ньому їздить і копає Ніка. Вперед — вісь +z,
## двері кабіни — з лівого боку (+x). Гусениці їдуть (шашки біжать по контуру, котки крутяться),
## кабіна повертається на 360°, стріла, рукоять і ківш рухаються гідроциліндрами, ківш копає землю
## (ями, брязкіт землі, насип там, де висипала). Де Ніка злізла — там екскаватор і стоїть.

const DigField := preload("res://scripts/dig_field.gd")
const S := 1.2                                    # у скільки разів модель більша за Blender (кабіна під зріст Ніки)
const SWING_G := Vector3(0.0, 1.0, 0.1)           # вісь повороту кабіни у системі glTF
const BOOM_R := [-52.0, 14.0]                     # межі кутів у градусах (як у Blender: + стріла вгору, рукоять вперед, ківш висипає)
const ARM_R := [-45.0, 35.0]
const BUCKET_R := [-60.0, 55.0]
const DIG_DEPTH := -0.85                          # на скільки нижче землі може зайти ківш (копає яму), м у грі
const SW_SPD := 1.0                               # швидкості, рад/с
const BM_SPD := 0.5
const AR_SPD := 0.7
const BK_SPD := 1.0
const TRACK_D := 0.9                              # відстань від осі до гусениці (Blender)
const CYL := ["Hyd_Boom_L", "Hyd_Boom_R", "Hyd_Arm", "Hyd_Bucket"]
# автокопання: стріла, рукоять, ківш (градуси), поворот кабіни (градуси від початку), що робимо дорогою
const AUTO := [
	[-24.0, 13.7, 10.6, 0.0, ""],        # опустити ківш до землі
	[-40.0, 10.0, 0.0, 0.0, "scoop"],    # заглибитись у яму
	[-44.0, 0.0, -35.0, 0.0, "scoop"],   # підтягти й загребти землю
	[8.0, -8.0, -40.0, 0.0, ""],         # підняти
	[8.0, -8.0, -40.0, 70.0, ""],        # повернути кабіну вбік
	[8.0, -8.0, 35.0, 70.0, "dump"],     # висипати
	[0.0, 0.0, 0.0, 0.0, ""],            # назад
]

var model: Node3D
var body: StaticBody3D
var area: Area3D
var speed := 0.0
var auto_dig := false
var touching := false                             # зуби ковша на землі
var load_k := 0.0                                 # скільки землі в ковші (0…1)

var _n := {}                                      # ім'я без суфікса → вузол
var _swing: Node3D
var _boom: Node3D
var _arm: Node3D
var _bucket: Node3D
var _door: Node3D
var _tip: Node3D
var _eye: Node3D
var _sw := 0.0                                    # кути у радіанах (як у Blender)
var _bm := 0.0
var _ar := 0.0
var _bk := 0.0
var _door_k := 0.0
var _door_want := 0.0
var _door_spd := 1.6
var _cleats: Array = []                           # [вузол, бік (0 — лівий, +x), t, x]
var _spin: Array = []                             # [вузол, бік, радіус]
var _phase := [0.0, 0.0]
var _ang := [0.0, 0.0]
var _path := PackedVector2Array()                 # контур гусениці (y, z у Blender)
var _plen := PackedFloat32Array()
var _ptotal := 1.0
var _dust: CPUParticles3D
var _load_mesh: MeshInstance3D
var _pits: Array = []
var _dirt: StandardMaterial3D
var _load_kind := "soil"                          # що в ковші: soil / gravel
var _heaps: Array = []                            # [вузол, обсяг]
var _last_pit := Vector3(INF, 0, INF)
var _auto_i := 0
var _auto_sw0 := 0.0
var _handle := Vector3.INF


func eb(x: float, y: float, z: float) -> Vector3:
	## Точка Blender (x, y, z) у системі екскаватора (вперед +z, ліворуч +x), з масштабом.
	return Vector3(-x, z, y) * S


func sw(x: float, y: float, z: float) -> Vector3:
	## Те саме, але для точки на кабіні — враховує поворот кабіни. Результат — глобальний.
	return _swing.global_transform * (Vector3(x, z, -y) - SWING_G)


func setup() -> bool:
	if not ResourceLoader.exists("res://assets/models/excavator.glb"):
		return false
	model = Node3D.new()
	model.name = "Model"
	model.rotation.y = PI
	model.scale = Vector3.ONE * S
	add_child(model)
	model.add_child(load("res://assets/models/excavator.glb").instantiate())
	var rx := RegEx.new()
	rx.compile("[._]\\d{3}$")
	for n in model.find_children("*", "Node3D", true, false):
		var nm := rx.sub(String(n.name), "")
		if not _n.has(nm):
			_n[nm] = n
		if nm == "Cleat":
			_cleats.append(n)
		elif nm == "Hub" or nm == "Roller":
			_spin.append([n, 0 if (n as Node3D).position.x < 0.0 else 1, 0.21 if nm == "Hub" else 0.12])
		(n as Node3D).set_meta("base", nm)
	_swing = _n.get("Swing")
	_boom = _n.get("Boom_Pivot")
	_arm = _n.get("Arm_Pivot")
	_bucket = _n.get("Bucket_Pivot")
	_door = _n.get("Door_Hinge")
	_tip = _n.get("Bucket_Tip")
	_eye = _n.get("Cab_Eye")
	if _swing == null or _boom == null or _arm == null or _bucket == null or _tip == null or _eye == null:
		push_warning("excavator.glb: немає опорних вузлів")
		return false
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visibility_range_end = 170.0
	_build_path()
	var cl2: Array = []
	for c in _cleats:
		var p2: Vector3 = (c as Node3D).position
		cl2.append([c, 0 if p2.x < 0.0 else 1, _param(-p2.z, p2.y), p2.x])
	_cleats = cl2
	_move_cleats()
	_hyd()
	# тверде тіло — Ніка не проходить крізь екскаватор (шар 1 << 17)
	body = StaticBody3D.new()
	body.collision_layer = 1 << 17
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(2.9, 2.6, 3.4)
	cs.shape = bx
	cs.position = Vector3(0, 1.3, 0)
	body.add_child(cs)
	add_child(body)
	area = Util.pick_area("excavator", Vector3(3.0, 3.2, 3.6), Vector3(0, 1.6, 0))
	add_child(area)
	add_child(Util.blob_shadow(2.6, 0.3))
	_make_fx()
	return true


func _make_fx() -> void:
	var dirt := Util.mat(Color(0.36, 0.25, 0.15), 1.0)
	_dirt = dirt
	_dust = CPUParticles3D.new()
	_dust.amount = 26
	_dust.lifetime = 0.8
	_dust.emitting = false
	_dust.local_coords = false
	_dust.direction = Vector3(0, 1, 0)
	_dust.spread = 55.0
	_dust.initial_velocity_min = 1.0
	_dust.initial_velocity_max = 2.4
	_dust.gravity = Vector3(0, -7.0, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	sm.radial_segments = 6
	sm.rings = 3
	sm.material = dirt
	_dust.mesh = sm
	_dust.scale = Vector3.ONE / S
	_tip.add_child(_dust)
	_load_mesh = MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.2
	lm.height = 0.4
	lm.radial_segments = 10
	lm.rings = 5
	_load_mesh.mesh = lm
	_load_mesh.material_override = dirt
	_load_mesh.position = Vector3(0.0, 0.2, -0.2)          # трохи за зубами, у ковші (система вузла Bucket_Tip)
	_load_mesh.visible = false
	_tip.add_child(_load_mesh)


# ------------------------------------------------------------------ гусениці
func _build_path() -> void:
	## Контур гусениці збоку: нижня гілка (уперед їде назад), задня дуга, верхня гілка, передня дуга.
	var pts := PackedVector2Array()
	var n := 14
	for i in n:
		pts.append(Vector2(lerpf(0.95, -0.95, float(i) / n), 0.0))
	for i in n:
		var a := -PI / 2.0 - PI * float(i) / n
		pts.append(Vector2(-0.95 + 0.4 * cos(a), 0.375 + 0.375 * sin(a)))
	for i in n:
		pts.append(Vector2(lerpf(-0.95, 0.95, float(i) / n), 0.75))
	for i in n:
		var a2 := PI / 2.0 - PI * float(i) / n
		pts.append(Vector2(0.95 + 0.4 * cos(a2), 0.375 + 0.375 * sin(a2)))
	_path = pts
	_plen = PackedFloat32Array()
	var acc := 0.0
	for i in pts.size():
		_plen.append(acc)
		acc += pts[i].distance_to(pts[(i + 1) % pts.size()])
	_ptotal = acc


func _param(y: float, z: float) -> float:
	var best := INF
	var tb := 0.0
	var q := Vector2(y, z)
	for i in _path.size():
		var a := _path[i]
		var b := _path[(i + 1) % _path.size()]
		var ab := b - a
		var u := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
		var d := q.distance_to(a + ab * u)
		if d < best:
			best = d
			tb = (_plen[i] + ab.length() * u) / _ptotal
	return tb


func _path_at(t: float) -> Vector2:
	var s := fposmod(t, 1.0) * _ptotal
	var lo := 0
	var hi := _path.size() - 1
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if _plen[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	var a := _path[lo]
	var b := _path[(lo + 1) % _path.size()]
	var seg := a.distance_to(b)
	return a.lerp(b, (s - _plen[lo]) / maxf(seg, 0.000001))


func _move_cleats() -> void:
	for c in _cleats:
		var p := _path_at(float(c[2]) + float(_phase[int(c[1])]))
		(c[0] as Node3D).position = Vector3(float(c[3]), p.y, -p.x)


func ride_anim(v: float, turn: float, dt: float) -> void:
	## v — швидкість уперед (м/с), turn — поворот проти годинникової (рад/с): внутрішня гусениця повільніша.
	speed = v
	var vl := v - turn * TRACK_D * S
	var vr := v + turn * TRACK_D * S
	if absf(vl) < 0.0005 and absf(vr) < 0.0005:
		return
	_phase[0] += vl * dt / (S * _ptotal)
	_phase[1] += vr * dt / (S * _ptotal)
	_ang[0] += vl * dt / S
	_ang[1] += vr * dt / S
	for sp in _spin:
		(sp[0] as Node3D).rotation.x = -float(_ang[int(sp[1])]) / float(sp[2])
	_move_cleats()


# ------------------------------------------------------------------ кабіна, стріла, ківш
func _set_pose() -> void:
	_swing.rotation.y = _sw
	_boom.rotation.x = _bm
	_arm.rotation.x = _ar
	_bucket.rotation.x = _bk


func _hyd() -> void:
	for c in CYL:
		var a: Node3D = _n.get(c + "_A")
		var b: Node3D = _n.get(c + "_B")
		var bd: Node3D = _n.get(c + "_Body")
		var rd: Node3D = _n.get(c + "_Rod")
		if a == null or b == null or bd == null or rd == null:
			continue
		var d := b.global_position - a.global_position
		if d.length() < 0.01:
			continue
		_aim(bd, a.global_position, d)
		_aim(rd, b.global_position, -d)


func _aim(n: Node3D, pos: Vector3, dir: Vector3) -> void:
	n.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, dir.normalized())).scaled(Vector3.ONE * S), pos)


func tip_height() -> float:
	return _tip.global_position.y - global_position.y


func tip_global() -> Vector3:
	return _tip.global_position


func work(dt: float, inp: Dictionary) -> void:
	## Щокадру, поки Ніка за важелями: inp — swing / boom / arm / bucket у межах −1…1.
	var si: float = inp.get("swing", 0.0)
	var bi: float = inp.get("boom", 0.0)
	var ai: float = inp.get("arm", 0.0)
	var ki: float = inp.get("bucket", 0.0)
	if auto_dig and (absf(si) > 0.3 or absf(bi) > 0.3 or absf(ai) > 0.3 or absf(ki) > 0.3):
		auto_dig = false                                  # Ніка взяла важелі сама
	var flag := ""
	if auto_dig:
		flag = _auto_step(dt)
	else:
		_sw = wrapf(_sw - si * SW_SPD * dt, -PI, PI)
		_bm = clampf(_bm + bi * BM_SPD * dt, deg_to_rad(BOOM_R[0]), deg_to_rad(BOOM_R[1]))
		_ar = clampf(_ar + ai * AR_SPD * dt, deg_to_rad(ARM_R[0]), deg_to_rad(ARM_R[1]))
		_bk = clampf(_bk + ki * BK_SPD * dt, deg_to_rad(BUCKET_R[0]), deg_to_rad(BUCKET_R[1]))
	var before := tip_height()
	var prev := [_bm, _ar, _bk]
	_set_pose()
	var h := tip_height()
	var tg := tip_global()
	var fld = DigField.at(tg.x, tg.z)
	var lim := DIG_DEPTH
	if fld:
		lim = fld.floor_h - 0.05                          # на ділянці копання — глибока яма, у щебні — до землі
	if h < lim and h < before:
		# ківш упирається в дно ями — нижче не йде (але тягнути рукоять і загрібати можна)
		_bm = prev[0]
		_ar = prev[1]
		_bk = prev[2]
		_set_pose()
		h = tip_height()
		tg = tip_global()
		fld = DigField.at(tg.x, tg.z)
	var surf := 0.0
	if fld:
		surf = fld.height_at(tg.x, tg.z)
	touching = h < surf + 0.1
	var moving := absf(si) + absf(bi) + absf(ai) + absf(ki) > 0.1 or auto_dig
	var scoop := touching and moving and (ai < -0.1 or ki < -0.1 or flag == "scoop" or (not auto_dig and (absf(si) > 0.1 or bi < -0.1)))
	_dust.emitting = touching and moving
	if touching and moving:
		if fld:
			fld.carve(tg, tg.y, 0.9)
		else:
			_dig_pit()
	if scoop and flag != "dump":
		_set_load_kind(fld.kind if fld else "soil")
	if scoop and flag != "dump":
		load_k = minf(1.0, load_k + dt * 0.45)
	if flag == "scoop":
		load_k = minf(1.0, load_k + dt * 0.9)
	var dumping := load_k > 0.02 and h > surf + 0.2 and (flag == "dump" or (not auto_dig and ki > 0.1 and _bk > deg_to_rad(15.0)))
	if dumping:
		var amount := minf(load_k, dt * 0.7)
		load_k -= amount
		_dump(amount)
	_load_mesh.visible = load_k > 0.03
	if _load_mesh.visible:
		_load_mesh.scale = Vector3(1.0, 0.55, 0.8) * (0.4 + 0.8 * load_k)


func _auto_step(dt: float) -> String:
	## Само: опустити, загребти, підняти, повернути вбік, висипати, назад — і знову.
	var w: Array = AUTO[_auto_i]
	var done := true
	var tsw := _auto_sw0 + deg_to_rad(float(w[3]))
	var d1 := angle_difference(_sw, tsw)
	_sw = wrapf(_sw + clampf(d1, -SW_SPD * 0.8 * dt, SW_SPD * 0.8 * dt), -PI, PI)
	if absf(d1) > 0.02:
		done = false
	var tb := deg_to_rad(float(w[0]))
	var ta := deg_to_rad(float(w[1]))
	var tk := deg_to_rad(float(w[2]))
	var e1 := tb - _bm
	var e2 := ta - _ar
	var e3 := tk - _bk
	_bm += clampf(e1, -BM_SPD * dt, BM_SPD * dt)
	_ar += clampf(e2, -AR_SPD * dt, AR_SPD * dt)
	_bk += clampf(e3, -BK_SPD * 0.8 * dt, BK_SPD * 0.8 * dt)
	if absf(e1) > 0.02 or absf(e2) > 0.02 or absf(e3) > 0.02:
		done = false
	var flag: String = w[4]
	if done:
		_auto_i = (_auto_i + 1) % AUTO.size()
		if _auto_i == 0:
			_last_pit = Vector3(INF, 0, INF)
	return flag


func toggle_auto() -> void:
	auto_dig = not auto_dig
	if auto_dig:
		_auto_i = 0
		_auto_sw0 = _sw


# ------------------------------------------------------------------ земля: ями й насипи
func _ground_y() -> float:
	return global_position.y


func _dig_pit() -> void:
	var p := tip_global()
	if Vector2(p.x - _last_pit.x, p.z - _last_pit.z).length() < 0.7:
		return
	_last_pit = p
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.55
	cm.bottom_radius = 0.55
	cm.height = 0.03
	cm.radial_segments = 14
	m.mesh = cm
	m.material_override = Util.mat(Color(0.2, 0.13, 0.08), 1.0)
	get_parent().add_child(m)
	m.global_position = Vector3(p.x, _ground_y() + 0.018, p.z)
	m.rotation.y = randf() * TAU
	_pits.append(m)
	if _pits.size() > 40:
		var old: Node3D = _pits.pop_front()
		if is_instance_valid(old):
			old.queue_free()


func _set_load_kind(k: String) -> void:
	if k == _load_kind or _dirt == null:
		return
	_load_kind = k
	_dirt.albedo_color = Color(0.62, 0.61, 0.58) if k == "gravel" else Color(0.36, 0.25, 0.15)


func _dump(amount: float) -> void:
	var p := tip_global()
	var fl = DigField.at(p.x, p.z)
	if fl:
		fl.bump(p, amount)                                # на ділянці — насипом у рельєф
		_dust.emitting = true
		return
	var heap: Node3D = null
	for h in _heaps:
		if is_instance_valid(h[0]) and Vector2(p.x - (h[0] as Node3D).global_position.x, p.z - (h[0] as Node3D).global_position.z).length() < 0.9:
			heap = h[0]
			h[1] = minf(1.0, float(h[1]) + amount * 0.35)
			_shape_heap(h)
			break
	if heap == null:
		var m := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.03
		cm.bottom_radius = 0.6
		cm.height = 0.5
		cm.radial_segments = 12
		m.mesh = cm
		m.material_override = Util.mat(Color(0.62, 0.61, 0.58) if _load_kind == "gravel" else Color(0.4, 0.28, 0.17), 1.0)
		get_parent().add_child(m)
		m.global_position = Vector3(p.x, _ground_y(), p.z)
		var h2 := [m, amount * 0.35]
		_shape_heap(h2)
		_heaps.append(h2)
		if _heaps.size() > 14:
			var o: Array = _heaps.pop_front()
			if is_instance_valid(o[0]):
				(o[0] as Node3D).queue_free()
	_dust.emitting = true


func _shape_heap(h: Array) -> void:
	var m: Node3D = h[0]
	var k: float = 0.45 + 1.3 * float(h[1])
	m.scale = Vector3(k, k * 0.9, k)
	m.global_position.y = _ground_y() + 0.25 * k * 0.9


# ------------------------------------------------------------------ двері й Ніка в кабіні
func open_door(on: bool, spd := 1.6) -> void:
	_door_want = 1.0 if on else 0.0
	_door_spd = spd


func door_k() -> float:
	return _door_k


func door_handle_global() -> Vector3:
	var hn: Node3D = _n.get("Door_Handle")
	if hn is MeshInstance3D:
		var ab := (hn as MeshInstance3D).get_aabb()
		return hn.global_transform * ab.get_center()
	return sw(-1.1, -0.08, 1.72)


func solid(on: bool) -> void:
	if body:
		body.collision_layer = (1 << 17) if on else 0


func nika_begin() -> void:
	auto_dig = false


func nika_end() -> void:
	auto_dig = false
	_dust.emitting = false
	speed = 0.0
	open_door(false)


func cab_points() -> Dictionary:
	return {"excav": true, "climb": eb(-2.0, 0.2, 0.0), "seat": seat_local(), "feet": [foot_local(0), foot_local(1)], "side": 1.0}


func seat_local() -> Vector3:
	return eb(-0.55, 0.0, 0.0) + Vector3(0, 1.95 * S, 0)


func foot_local(i: int) -> Vector3:
	return eb(-0.63 if i == 0 else -0.47, 0.74, 1.8) + Vector3(0, 0.08, 0)


func seat_global() -> Vector3:
	return sw(-0.55, 0.0, 1.95)


func foot_global(i: int) -> Vector3:
	return sw(-0.63 if i == 0 else -0.47, 0.74, 1.8) + Vector3(0, 0.08, 0)


func grip_global(left: bool) -> Vector3:
	## Кисті на верхівках важелів (ліва рука — на лівому важелі).
	return sw(-0.835 if left else -0.265, 0.5, 1.93)


func cab_yaw() -> float:
	var f := -_swing.global_transform.basis.z
	return atan2(f.x, f.z)


func eye_node() -> Node3D:
	return _eye


func eye_basis() -> Basis:
	return _swing.global_transform.basis.orthonormalized()


func cab_home() -> bool:
	return absf(_sw) < 0.02


func step_home(dt: float) -> bool:
	## Поки Ніка сідає чи злазить, кабіна має дивитися вперед (двері — над гусеницею).
	_sw = move_toward(_sw, 0.0, 1.4 * dt)
	_set_pose()
	return cab_home()


func _process(delta: float) -> void:
	if _door and absf(_door_k - _door_want) > 0.001:
		_door_k = move_toward(_door_k, _door_want, delta * _door_spd)
		var e := _door_k * _door_k * (3.0 - 2.0 * _door_k)
		_door.rotation.y = -deg_to_rad(100.0) * e
	if _swing:
		_hyd()
