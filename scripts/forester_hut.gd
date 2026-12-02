extends RefCounted
class_name ForesterHut
## Будинок лісника в північному лісі (assets/models/forester_hut.glb, Meshy-ізба з вирізаним проходом, двома стулками дверей
## і меблями) та сам лісник (assets/models/forester.glb). Усе вмонтоване в механізми Bazaar: стіни й підлога з колайдерами,
## «будівля» (камера зсередини, світло), двері, що відчиняються, меблі, на які Ніка може сісти чи лягти.
## Система координат будинку: початок — середина підлоги, +z — до дверей (на південь), метри.

const FILE := "res://assets/models/forester_hut.glb"
const FOLK := "forester"
const FOLK_H := 1.8
const WALK := 1.25                          # м/с
const FAR := 130.0                          # далі від камери лісник «завмирає» (економія)
const SLEEP_FROM := 21.5
const SLEEP_TO := 6.0
const OUT_FROM := 7.5
const OUT_TO := 18.5

# маршрут (у системі будинку)
const SIT_AT := Vector3(-0.35, 0.0, 0.80)           # стілець біля столу (дивиться на північ, до столу)
const SIT_YAW := PI
const BED_SIDE := Vector3(1.2, 0.0, -1.2)           # збоку від ліжка
const BED_ROOT := Vector3(2.12, 0.74, -0.55)        # ноги лежачого; голова — на північ, на подушці
const HUB := Vector3(1.0, 0.0, 1.5)
const CH_BACK := Vector3(-0.35, 0.0, 1.4)
const DOOR_IN := Vector3(1.455, 0.0, 1.9)
const DOORWAY := Vector3(1.455, 0.16, 2.62)
const PORCH := Vector3(1.455, 0.16, 3.3)
const DECK_EDGE := Vector3(1.455, 0.16, 3.95)
const YARD := Vector3(1.455, 0.0, 4.7)
# обхід галявини за годинниковою стрілкою (з подвір'я); пауза — на узліссі біля болота
const LOOP := [Vector3(3.2, 0, 5.8), Vector3(6.0, 0, 3.2), Vector3(6.3, 0, -3.2), Vector3(3.4, 0, -7.0), Vector3(-0.5, 0, -8.0),
	Vector3(-4.4, 0, -6.6), Vector3(-6.2, 0, -2.0), Vector3(-6.0, 0, 3.4), Vector3(-2.6, 0, 5.8)]
const LOOKOUT := 4                                   # індекс точки LOOP, де він дивиться на болото

const LINES := ["Добридень, Ніко! Я тутешній лісник. Ліс бережу — а він береже мене.",
	"До болота не наближайся: під мохом глибоко. Тримайся стежки!",
	"Гриби бери лише знайомі. Не знаєш — залиш, хай росте.",
	"Чуєш, як верхівки сосен шумлять? То ліс розмовляє.",
	"Заходь у хату, коли замерзнеш: заварю чаю з лісових трав."]

var bz                                  # Bazaar
var holder: Node3D
var door_l: MeshInstance3D
var door_r: MeshInstance3D
var b: Dictionary = {}                  # «будівля» для Bazaar.buildings
var sd: Dictionary = {}                 # продавець-словник лісника (Bazaar._add_folk)
var _st := ""                           # "", lie, sit, walk, pause
var _goal := ""
var _path: Array = []
var _pi := 0
var _waits := {}                        # індекс точки шляху → секунд стояти
var _timer := 0.0
var _doors_open := false
var _talking := false
var wolves: Array = []                   # три вовки на галявині


func build(bazaar) -> void:
	bz = bazaar
	if not ResourceLoader.exists(FILE):
		return
	holder = Node3D.new()
	holder.name = "Хата_Лісника"
	bz.add_child(holder)
	holder.global_position = ForesterSite.C
	var inst: Node3D = load(FILE).instantiate()
	holder.add_child(inst)
	var body := inst.find_child("Body", true, false) as MeshInstance3D
	if body:
		body.visibility_range_end = 220.0
		body.visibility_range_end_margin = 10.0
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	door_l = inst.find_child("DoorL", true, false) as MeshInstance3D
	door_r = inst.find_child("DoorR", true, false) as MeshInstance3D
	for dn in [door_l, door_r]:
		if dn:
			(dn as MeshInstance3D).visibility_range_end = 70.0
			(dn as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	var fr := inst.find_child("Frame", true, false) as MeshInstance3D
	if fr:
		fr.visibility_range_end = 70.0
	b = {"node": holder, "kind": "house", "roofs": [], "box": AABB(Vector3(-2.7, 0.0, -2.42), Vector3(5.4, 2.55, 4.84)),
		"name": "Хата_Лісника", "furn": []}
	_colliders()
	_furniture(inst)
	bz.buildings.append(b)
	if door_l:
		bz._add_door(door_l, holder, false)
	if door_r:
		bz._add_door(door_r, holder, false)
	bz.extra_areas.append(ForesterSite.area_world())
	_make_forester()
	_make_wolves()


func _make_wolves() -> void:
	## Три вовки (копії однієї моделі) живуть за болотом, на північ від хати; вузол вовка — дитина хати (координати локальні).
	if not Models.exists("wolf"):
		return
	var spots := [Vector3(-3.0, 0, -58.0), Vector3(4.0, 0, -62.0), Vector3(-8.0, 0, -66.0)]   # лігво: світ (-26, -428) ± кілька метрів
	for sp in spots:
		var w: Node3D = preload("res://scripts/wolf.gd").new()
		holder.add_child(w)
		w.setup(sp, randf() * TAU)
		wolves.append(w)


func _wall(x0: float, x1: float, z0: float, z1: float, h := 2.7) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(x1 - x0, h, z1 - z0)
	cs.shape = bx
	bz.walls.add_child(cs)
	cs.global_transform = holder.global_transform * Transform3D(Basis(), Vector3((x0 + x1) / 2.0, h / 2.0, (z0 + z1) / 2.0))


func _colliders() -> void:
	# стіни (зовнішні грані ±3.03 × −2.69…2.66; прохід у передній стіні — x 0.94…1.97)
	_wall(-3.04, -2.75, -2.70, 2.67)                 # ліва
	_wall(2.76, 3.04, -2.70, 2.67)                   # права
	_wall(-3.04, 3.04, -2.70, -2.47)                 # задня
	_wall(-3.04, 0.94, 2.47, 2.67)                   # передня, ліворуч від дверей
	_wall(1.97, 3.04, 2.47, 2.67)                    # передня, праворуч від дверей
	_wall(0.56, 0.72, 2.67, 3.85, 2.3)               # дощана стінка ґанку зліва
	# підлога ґанку й порога: на 16 см вища за кімнату (Ніка й лісник сходять з неї)
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(2.5, 0.4, 1.5)
	cs.shape = bx
	bz.floors.add_child(cs)
	cs.global_transform = holder.global_transform * Transform3D(Basis(), Vector3(1.8, 0.16 - 0.2, 3.2))


func _furniture(inst: Node) -> void:
	for nm in ["Stove", "StoveMouth", "Table", "Chair1", "Chair2", "Bench", "Bed", "Chest", "Rug"]:
		var mi := inst.find_child(nm, true, false) as MeshInstance3D
		if mi == null:
			continue
		mi.visibility_range_end = 45.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		match nm:
			"Stove", "Chest":
				bz._solid(mi, true)
			"Table":
				mi.name = "ЛісникСтіл"                  # Bazaar.table_of шукає стіл за назвою
				bz._solid(mi, true)
				bz._furn(mi, "drink", b)
			"Bed":
				bz._solid(mi, true)
				bz._furn(mi, "lie", b)
			"Chair1", "Chair2", "Bench":
				bz._solid_box(mi)
				bz._furn(mi, "sit", b)


func _make_forester() -> void:
	bz._add_folk(FOLK, holder, SIT_AT, SIT_YAW, FOLK_H, String(LINES[0]), false)
	if bz.sellers.is_empty():
		return
	var s: Dictionary = bz.sellers[bz.sellers.size() - 1]
	if s["node"].get_parent() != holder:
		return
	sd = s
	sd["lines"] = LINES
	sd["voice"] = "vakula"
	sd["h"] = FOLK_H
	sd["idle2"] = String(sd["idle"])
	sd["idle"] = ""                          # анімацією керуємо самі (Bazaar не вмикає «спокій» поверх сидіння)
	sd["front"] = (sd["node"] as Node3D).global_position
	var ap: AnimationPlayer = sd["ap"]
	sd["walk"] = Models.find_anim(ap, ["walking", "walk"])
	sd["sit_anim"] = Models.find_anim(ap, ["stand_to_sit"])
	sd["stand_anim"] = Models.find_anim(ap, ["sit_to_stand"])
	if ap:
		if String(sd["walk"]) != "":
			Models.set_loop(ap, [sd["walk"]])
		if String(sd["sit_anim"]) != "":
			ap.get_animation(sd["sit_anim"]).loop_mode = Animation.LOOP_NONE
		if String(sd["idle2"]) != "":
			Models.set_loop(ap, [sd["idle2"]])


# ------------------------------------------------------------------ щокадру
func step(delta: float, cam: Vector3, me: Vector3) -> void:
	for w in wolves:
		w.step(delta, cam, me)
	if sd.is_empty():
		return
	var hn: Node3D = sd["node"]
	sd["pos"] = hn.global_position
	sd["front"] = hn.global_position + hn.global_transform.basis * Vector3(0, 0, 0.9)
	if hn.global_position.distance_to(cam) > FAR:
		return
	# розмовляє з Нікою: стоїть і дивиться на неї
	if float(sd.get("left", 0.0)) > 0.0 and _st != "lie":
		_talking = true
		if me != Vector3.INF:
			var l: Vector3 = holder.to_local(me) - hn.position
			if Vector2(l.x, l.z).length() > 0.05:
				hn.rotation.y = lerp_angle(hn.rotation.y, atan2(l.x, l.z), 1.0 - exp(-delta * 6.0))
		return
	if _talking:
		_talking = false
		_resume_anim()
	var h := Game.hour()
	var asleep := h >= SLEEP_FROM or h < SLEEP_TO
	match _st:
		"":
			if asleep:
				_lie_down()
			else:
				_sit_down()
		"lie":
			if not asleep:
				_upright(BED_SIDE, PI)
				_go([HUB, CH_BACK, SIT_AT], "sit")
		"sit":
			_timer -= delta
			if asleep:
				_upright(SIT_AT, SIT_YAW)
				_go([CH_BACK, HUB, BED_SIDE], "lie")
			elif _timer <= 0.0 and h >= OUT_FROM and h < OUT_TO:
				_upright(SIT_AT, SIT_YAW)
				_go(_out_path(), "patrol")
			elif _timer <= 0.0:
				_timer = 30.0
		"walk":
			_walk(delta)
		"pause":
			_timer -= delta
			if _timer <= 0.0:
				_st = "walk"
				_play(String(sd.get("walk", "")), 0.3)
	_doors(hn)


func _out_path() -> Array:
	var p: Array = [CH_BACK, HUB, DOOR_IN, DOORWAY, PORCH, DECK_EDGE, YARD]
	p.append_array(LOOP)
	p.append_array([YARD, DECK_EDGE, PORCH, DOORWAY, DOOR_IN, HUB, CH_BACK, SIT_AT])
	return p


func _go(path: Array, goal: String) -> void:
	_path = path
	_pi = 0
	_goal = goal
	_waits.clear()
	if goal == "patrol":
		_goal = "sit"                         # після обходу — за стіл
		_waits[7 + LOOKOUT] = 7.0             # пауза на узліссі (після 7 точок виходу)
	_st = "walk"
	_play(String(sd.get("walk", "")), 0.3)


func _walk(delta: float) -> void:
	var hn: Node3D = sd["node"]
	if _pi >= _path.size():
		match _goal:
			"lie":
				_lie_down()
			_:
				_sit_down()
		return
	var tgt: Vector3 = _path[_pi]
	var d := tgt - hn.position
	var fd := Vector2(d.x, d.z).length()
	var stp := WALK * delta
	if fd <= stp + 0.02:
		hn.position = tgt
		if _waits.has(_pi):
			_timer = float(_waits[_pi])
			_st = "pause"
			_play(String(sd.get("idle2", "")), 0.4)
		_pi += 1
	else:
		hn.position += d * (stp / fd)
		hn.rotation.y = lerp_angle(hn.rotation.y, atan2(d.x, d.z), 1.0 - exp(-delta * 8.0))


func _doors(hn: Node3D) -> void:
	## Двері відчиняються (і тримаються), поки лісник проходить крізь ґанок.
	if door_l == null or door_r == null:
		return
	var p := holder.to_local(hn.global_position)
	var near := Vector2(p.x - DOORWAY.x, p.z - 3.3).length() < 2.6 and p.z > 1.2
	if near and not _doors_open:
		_doors_open = true
		bz.npc_door(door_l, true, hn.global_position)
		bz.npc_door(door_r, true, hn.global_position)
	elif not near and _doors_open:
		_doors_open = false
		bz.npc_door(door_l, false)
		bz.npc_door(door_r, false)


func _play(anim: String, blend := 0.25, speed := 1.0) -> void:
	bz._play(sd, anim, blend, speed)


func _resume_anim() -> void:
	match _st:
		"walk":
			_play(String(sd.get("walk", "")), 0.3)
		"lie":
			_play(String(sd.get("idle2", "")), 0.3, 0.3)
		"sit":
			_play(String(sd.get("sit_anim", "")), 0.1)
			var ap: AnimationPlayer = sd["ap"]
			if ap and ap.is_playing():
				ap.seek(ap.current_animation_length, true)     # лишається сидіти
		_:
			_play(String(sd.get("idle2", "")), 0.3)


func _upright(at: Vector3, yaw: float) -> void:
	bz._upright(sd, at, yaw)


func _lie_down() -> void:
	var hn: Node3D = sd["node"]
	hn.position = BED_ROOT
	hn.rotation = Vector3(-PI / 2.0, 0.0, 0.0)            # на спині, голова — до північної стіни
	_st = "lie"
	_play(String(sd.get("idle2", "")), 0.3, 0.3)


func _sit_down() -> void:
	_upright(SIT_AT, SIT_YAW)
	_st = "sit"
	_timer = randf_range(40.0, 80.0)
	if String(sd.get("sit_anim", "")) != "":
		_play(String(sd["sit_anim"]), 0.3)
	else:
		_play(String(sd.get("idle2", "")), 0.3)
