extends Node
## Сюжет «Серце Диво-Світу»: розділи, рівні й місії (основні ★ і побічні ○).
## Дані рівнів — у scripts/story_data.gd. Стан — Game.state["story"] (зберігається разом із грою).
## Види місій:
##   talk       — дійти до місця/людини (target) → діалог (lines)
##   talk_many  — обійти кількох людей (targets: [ключ, хто, слова])
##   collect    — зібрати предмети (item, count), що світяться біля target (spots — зсуви в метрах)
##   event      — подія гри Game.emit_event (ev, count)
##   puzzle     — головоломка (puzzle: note/simon/gears/rhythm); target "" — одразу, інакше біля місця
##   chase      — наздогнати втікача (runner: mouse/dog), що бігає колом path біля target

signal changed

const Data := preload("res://scripts/story_data.gd")
const UIScript := preload("res://scripts/story_ui.gd")

const REACH := 3.2               # м: «дійшла» до місця
const PICK_R := 1.7              # м: підібрала предмет
const CATCH_R := 1.8             # м: наздогнала втікача
const RUNNER_SPEED := 1.9        # м/с (Ніка бігає 2,2)

var main: Node = null
var ui = null
var root3d: Node3D = null
var items := {}                  # id місії → [вузли предметів]
var runners := {}                # id місії → {node, path, i, wait}
var beacon: Node3D = null        # світний стовп над ціллю основної місії
var bell_spirit: Node3D = null   # Дзвіночок — летить поруч із Нікою
var _near := {}                  # місії, біля цілі яких уже стоїмо (щоб діалог не повторювався)
var _acc := 0.0
var _busy := false               # показуємо діалоги місії — не перевіряємо нові
var _t := 0.0


func _ready() -> void:
	Game.event.connect(on_event)


func st() -> Dictionary:
	if not Game.state.has("story") or typeof(Game.state["story"]) != TYPE_DICTIONARY:
		Game.state["story"] = {}
	var s: Dictionary = Game.state["story"]
	for k in ["done", "prog", "picked"]:
		if not s.has(k) or typeof(s[k]) != TYPE_DICTIONARY:
			s[k] = {}
	if not s.has("level"):
		s["level"] = 0
	if not s.has("started"):
		s["started"] = false
	return s


func started() -> bool:
	return bool(st()["started"])


func level() -> Dictionary:
	var i: int = int(st()["level"])
	return Data.LEVELS[i] if i < Data.LEVELS.size() else {}


func chapter_done() -> bool:
	return int(st()["level"]) >= Data.LEVELS.size()


func is_done(mid: String) -> bool:
	return bool(st()["done"].get(mid, false))


func prog(mid: String) -> int:
	return int(st()["prog"].get(mid, 0))


func spirit_on() -> bool:
	return is_done(Data.SPIRIT_AFTER)


# ------------------------------------------------------------------ які місії зараз відкриті
func active_missions() -> Array:
	## Основні — по черзі (лише перша незроблена), побічні — усі незроблені.
	var out: Array = []
	var lv := level()
	if lv.is_empty() or not started():
		return out
	var main_found := false
	for m in lv["missions"]:
		if is_done(m["id"]):
			continue
		if m.get("main", false):
			if main_found:
				continue
			main_found = true
		out.append(m)
	return out


func main_mission() -> Dictionary:
	for m in active_missions():
		if m.get("main", false):
			return m
	return {}


func count_of(m: Dictionary) -> int:
	match String(m["kind"]):
		"collect", "event":
			return int(m.get("count", 1))
		"talk_many":
			return (m["targets"] as Array).size()
	return 1


# ------------------------------------------------------------------ початок
func begin() -> void:
	var s := st()
	if s["started"]:
		return
	s["started"] = true
	s["level"] = 0
	Game.save_game()
	_level_intro()
	changed.emit()


func _level_intro() -> void:
	var lv := level()
	if lv.is_empty():
		return
	_audio("page", -6.0)
	if ui:
		ui.banner("Рівень %d" % int(lv["n"]), lv["title"])
	_say(lv.get("intro", []), func(): _mission_starts())


func _mission_starts() -> void:
	## Показати вступ кожної нової місії один раз.
	var s := st()
	var shown: Dictionary = s.get("shown", {})
	s["shown"] = shown
	var lines: Array = []
	for m in active_missions():
		if shown.get(m["id"], false):
			continue
		shown[m["id"]] = true
		if m.has("start"):
			lines.append_array(m["start"])
	_sync_world()
	if not lines.is_empty():
		_say(lines)
	changed.emit()


# ------------------------------------------------------------------ виконання
func on_event(name: String) -> void:
	for m in active_missions():
		if m["kind"] == "event" and m["ev"] == name:
			_add_prog(m)


func _add_prog(m: Dictionary, n := 1) -> void:
	var s := st()
	var p: int = prog(m["id"]) + n
	s["prog"][m["id"]] = p
	if p >= count_of(m):
		complete(m)
	else:
		_audio("pop", -6.0, 1.2)
		if ui:
			ui.toast("%s  %d/%d" % [m["short"], p, count_of(m)])
		changed.emit()


func complete(m: Dictionary) -> void:
	var s := st()
	if is_done(m["id"]):
		return
	s["done"][m["id"]] = true
	s["prog"][m["id"]] = count_of(m)
	var r := int(m.get("reward", 5))
	Game.add_coins(r)
	_audio("well_done", -4.0)
	if ui:
		ui.toast("✓ %s   +%d ●" % [m["short"], r], 3.0)
	_clear_items(m["id"])
	_clear_runner(m["id"])
	Game.save_game()
	var lines: Array = m.get("done", [])
	_busy = true
	_say(lines, func():
		_busy = false
		if m["id"] == Data.SPIRIT_AFTER:
			_ensure_spirit()
		_check_level())
	changed.emit()


func _check_level() -> void:
	var lv := level()
	if lv.is_empty():
		return
	for m in lv["missions"]:
		if m.get("main", false) and not is_done(m["id"]):
			_mission_starts()
			return
	# усі основні місії рівня зроблено
	var s := st()
	Game.add_coins(int(lv.get("reward", 20)))
	_audio("win", -4.0)
	var stars := 1
	var sides := 0
	var sides_done := 0
	for m in lv["missions"]:
		if not m.get("main", false):
			sides += 1
			if is_done(m["id"]):
				sides_done += 1
	if sides_done >= 1:
		stars = 2
	if sides > 0 and sides_done == sides:
		stars = 3
	var stars_d: Dictionary = s.get("stars", {})
	stars_d[lv["id"]] = stars
	s["stars"] = stars_d
	for m in lv["missions"]:            # незроблені побічні — лишаються в минулому рівні
		_clear_items(m["id"])
		_clear_runner(m["id"])
	s["level"] = int(s["level"]) + 1
	Game.save_game()
	if ui:
		ui.banner("Рівень %d пройдено!" % int(lv["n"]), "★".repeat(stars) + "☆".repeat(3 - stars) + "   +%d ●" % int(lv.get("reward", 20)))
	_say(lv.get("outro", []), func():
		if chapter_done():
			_say(Data.CHAPTER_END)
			_sync_world()
			changed.emit()
		else:
			_level_intro())
	changed.emit()


# ------------------------------------------------------------------ кожен кадр
func _process(delta: float) -> void:
	_t += delta
	if main == null or not is_instance_valid(main):
		main = get_tree().current_scene
		if main == null or main.get("hud") == null or main.hud == null or main.get("world") == null:
			main = null
			return
		_attach()
	if not started():
		return
	_anim(delta)
	_acc += delta
	if _acc < 0.2:
		return
	var dt := _acc
	_acc = 0.0
	if _busy or (main.hud and main.hud.dialog_open()):
		return
	var me: Vector3 = main._player_pos()
	for m in active_missions():
		var id: String = m["id"]
		match String(m["kind"]):
			"talk":
				var p := target(m["target"])
				if p != Vector3.INF and _flat(me, p) < float(m.get("r", REACH)):
					_busy = true
					_say(m.get("lines", []), func():
						_busy = false
						complete(m))
					return
			"talk_many":
				var got: Dictionary = st()["prog"].get(id + "_who", {})
				for t in m["targets"]:
					if got.get(t[0], false):
						continue
					var p := target(t[0])
					if p != Vector3.INF and _flat(me, p) < REACH + 0.6:
						got[t[0]] = true
						st()["prog"][id + "_who"] = got
						_busy = true
						_say([[t[1], t[2]]], func():
							_busy = false
							_add_prog(m))
						return
			"collect":
				for n in items.get(id, []):
					if is_instance_valid(n) and n.visible and _flat(me, n.global_position) < PICK_R:
						n.visible = false
						st()["picked"][n.get_meta("key")] = true
						_audio("sparkle", -6.0)
						_add_prog(m)
						return
			"puzzle":
				var p := Vector3.INF if String(m.get("target", "")) == "" else target(m["target"])
				var near := p == Vector3.INF or _flat(me, p) < float(m.get("r", REACH))
				if near and not _near.get(id, false) and ui and not ui.puzzle_open():
					_near[id] = true
					ui.open_puzzle(m["puzzle"], func(ok: bool):         # закрили, не розв'язавши, — знову з журналу («Грати») або підійди ще раз
						if ok:
							complete(m))
				elif not near:
					_near.erase(id)
			"chase":
				_run_chase(m, me, dt)
	_update_beacon()


func retry_puzzle(mid: String) -> void:
	_near.erase(mid)


# ------------------------------------------------------------------ цілі у світі
func target(key: String) -> Vector3:
	if main == null:
		return Vector3.INF
	var w = main.world
	var bz = w.outer.bazaar if w and w.outer else null
	if key.begins_with("seller:"):
		if bz == null:
			return Vector3.INF
		var n = bz.root.find_child(key.substr(7), true, false)
		return (n as Node3D).global_position if n is Node3D else Vector3.INF
	match key:
		"granny":
			var g = main.get("granny")
			if g and is_instance_valid(g) and g.visible and not bool(g.get("in_room")) and not bool(g.get("in_house")):
				return g.global_position
			return w.HOUSE_POS + Vector3(0, 0, 4.0)
		"yard":
			return w.HOUSE_POS + Vector3(0, 0, 8.0)
		"church":
			if bz:
				for b in bz.buildings:
					if b["kind"] == "church":
						var nd: Node3D = b["node"]
						var bx: AABB = b["box"]
						var c: Vector3 = nd.global_transform * bx.get_center()
						var best := Vector3.INF
						for d in bz.doors:                      # двері церкви — найближчі до її середини
							var dp: Vector3 = d["pos"]
							if _flat(dp, c) < 14.0 and (best == Vector3.INF or _flat(dp, c) < _flat(best, c)):
								best = dp
						if best == Vector3.INF:
							return nd.global_transform * Vector3(0, 0, bx.end.z + 2.2)
						var out := best - c
						out.y = 0.0
						return Vector3(best.x, 0, best.z) + out.normalized() * 2.5    # перед дверима, надворі
			return Vector3.INF
		"bazaar":
			return bz.root.global_transform * Vector3(11.0, 0, -3.0) if bz else Vector3.INF
		"clockstall":
			return bz.root.global_transform * Vector3(31.0, 0, -3.0) if bz else Vector3.INF
		"forge":
			return Vector3(-139.5, 0, 74.8)          # перед ковалем біля ковадла
		"dig":
			return Vector3(-72.0, 0, 66.0)
		"farm":
			return Vector3(-176.0, 0, 55.0)
	return Vector3.INF


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, Util.bridge_y(p), p.z)


# ------------------------------------------------------------------ предмети, втікачі, світло
func _attach() -> void:
	root3d = Node3D.new()
	root3d.name = "Story"
	main.add_child(root3d)
	ui = UIScript.new()
	ui.story = self
	main.hud.add_child(ui)
	_build_clock_stall()
	_sync_world()
	if spirit_on():
		_ensure_spirit()
	changed.emit()


func _sync_world() -> void:
	if root3d == null:
		return
	for m in active_missions():
		var id: String = m["id"]
		if m["kind"] == "collect" and not items.has(id):
			var base := target(m["target"])
			if base == Vector3.INF:
				continue
			var a: Array = []
			var spots: Array = m["spots"]
			for i in spots.size():
				var key := "%s_%d" % [id, i]
				var n := _make_item(String(m["item"]))
				n.set_meta("key", key)
				root3d.add_child(n)
				n.global_position = _ground(_off(m, base, spots[i])) + Vector3(0, 0.35, 0)
				n.visible = not st()["picked"].get(key, false)
				a.append(n)
			items[id] = a
		elif m["kind"] == "chase" and not runners.has(id):
			var base := target(m["target"])
			if base == Vector3.INF:
				continue
			var path: Array = []
			for o in m["path"]:
				path.append(_off(m, base, o))
			var r := _make_runner(String(m["runner"]))
			root3d.add_child(r)
			r.global_position = _ground(path[0])
			runners[id] = {"node": r, "path": path, "i": 1, "wait": 0.0, "fleeing": false}


func _off(m: Dictionary, base: Vector3, o: Vector3) -> Vector3:
	## Зсув від цілі: у системі світу або базару (frame: "bazaar").
	if m.get("frame", "") == "bazaar" and main and main.world and main.world.outer and main.world.outer.bazaar:
		var b: Basis = (main.world.outer.bazaar.root as Node3D).global_transform.basis.orthonormalized()
		return base + b * o
	return base + o


func _build_clock_stall() -> void:
	## Зачинений ларьок Годинникаря в кінці базарного ряду: стовпчик із табличкою й мідні шестерні.
	var p := target("clockstall")
	if p == Vector3.INF:
		return
	var n := Node3D.new()
	n.name = "ЛарьокГодинникаря"
	root3d.add_child(n)
	n.global_position = _ground(p) + Vector3(0, 0, 0)
	var wood := Util.mat(Color(0.42, 0.28, 0.16), 0.8)
	var cu := Util.mat(Color(0.8, 0.5, 0.25), 0.35, 0.85)
	n.add_child(Util.box(Vector3(1.6, 1.0, 0.8), wood, Vector3(0, 0.5, 0)))
	n.add_child(Util.box(Vector3(1.8, 0.08, 1.0), wood, Vector3(0, 1.05, 0)))
	for i in 3:
		n.add_child(Util.cyl(0.12 + i * 0.05, 0.12 + i * 0.05, 0.03, cu, Vector3(-0.5 + i * 0.5, 1.25 + i * 0.05, 0), Vector3(PI / 2, 0, 0)))
	n.add_child(Util.cyl(0.04, 0.04, 2.4, wood, Vector3(0.95, 1.2, 0)))
	var lb := Label3D.new()
	lb.text = "Годинникар\nРемонт часу\n(зачинено)"
	lb.font_size = 48
	lb.outline_size = 10
	lb.modulate = Color(1, 0.9, 0.7)
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.position = Vector3(0, 2.2, 0)
	n.add_child(lb)


func _clear_items(id: String) -> void:
	for n in items.get(id, []):
		if is_instance_valid(n):
			n.queue_free()
	items.erase(id)


func _clear_runner(id: String) -> void:
	if runners.has(id):
		var r: Node3D = runners[id]["node"]
		if is_instance_valid(r):
			r.queue_free()
		runners.erase(id)


func _run_chase(m: Dictionary, me: Vector3, dt: float) -> void:
	var id: String = m["id"]
	if not runners.has(id):
		return
	var r: Dictionary = runners[id]
	var n: Node3D = r["node"]
	var d := _flat(me, n.global_position)
	if d < CATCH_R:
		_busy = true
		complete(m)
		return
	# далеко — втікач чекає, озирається; близько — тікає далі колом
	r["fleeing"] = d < 14.0
	if not r["fleeing"]:
		return
	if r["wait"] > 0.0:
		r["wait"] -= dt
		return
	var path: Array = r["path"]
	var goal: Vector3 = path[r["i"]]
	var to := goal - n.global_position
	to.y = 0.0
	var step := RUNNER_SPEED * dt
	if to.length() <= step:
		n.global_position = _ground(goal)
		r["i"] = (int(r["i"]) + 1) % path.size()
		r["wait"] = 0.9                       # на кожному розі зупиняється — можна наздогнати
	else:
		var np := n.global_position + to.normalized() * step
		n.global_position = _ground(np)
		n.rotation.y = atan2(to.x, to.z)


func _anim(delta: float) -> void:
	for id in items:
		for n in items[id]:
			if is_instance_valid(n) and n.visible:
				n.rotation.y += delta * 1.6
	for id in runners:
		var n: Node3D = runners[id]["node"]
		if is_instance_valid(n) and n.get_child_count() > 0:
			var body := n.get_child(0) as Node3D
			body.position.y = absf(sin(_t * 12.0)) * 0.05 if runners[id]["fleeing"] else 0.0
	if bell_spirit and is_instance_valid(bell_spirit) and main:
		var me: Vector3 = main._player_pos()
		var want := me + Vector3(0.7, 1.7 + sin(_t * 2.2) * 0.12, 0.5)
		var mm := main_mission()
		if not mm.is_empty():
			var tp := _mission_point(mm)
			if tp != Vector3.INF and _flat(me, tp) > 6.0:
				var dir := (tp - me)
				dir.y = 0.0
				want = me + dir.normalized() * 1.3 + Vector3(0, 1.7 + sin(_t * 2.2) * 0.12, 0)   # летить попереду — показує дорогу
		bell_spirit.global_position = bell_spirit.global_position.lerp(want, minf(1.0, delta * 3.0))
		bell_spirit.rotation.y += delta * 2.0


func _mission_point(m: Dictionary) -> Vector3:
	match String(m["kind"]):
		"collect":
			var best := Vector3.INF
			var bd := INF
			var me: Vector3 = main._player_pos()
			for n in items.get(m["id"], []):
				if is_instance_valid(n) and n.visible:
					var d := _flat(me, n.global_position)
					if d < bd:
						bd = d
						best = n.global_position
			return best
		"chase":
			if runners.has(m["id"]):
				return (runners[m["id"]]["node"] as Node3D).global_position
		"talk_many":
			var got: Dictionary = st()["prog"].get(String(m["id"]) + "_who", {})
			for t in m["targets"]:
				if not got.get(t[0], false):
					return target(t[0])
		"event":
			return Vector3.INF
		_:
			if String(m.get("target", "")) != "":
				return target(m["target"])
	return Vector3.INF


func mission_point(m: Dictionary) -> Vector3:
	return _mission_point(m) if main else Vector3.INF


func distance_to(m: Dictionary) -> float:
	var p := mission_point(m)
	if p == Vector3.INF or main == null:
		return -1.0
	return _flat(main._player_pos(), p)


func _update_beacon() -> void:
	var mm := main_mission()
	var p := Vector3.INF if mm.is_empty() else _mission_point(mm)
	if p == Vector3.INF or mm["kind"] == "chase":
		if beacon:
			beacon.visible = false
		return
	if beacon == null:
		beacon = Node3D.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.85, 0.35, 0.28)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var c := Util.cyl(0.35, 0.6, 7.0, mat, Vector3(0, 3.5, 0))
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beacon.add_child(c)
		var lb := Label3D.new()
		lb.text = "★"
		lb.font_size = 96
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.modulate = Color(1, 0.85, 0.2)
		lb.outline_size = 12
		lb.position = Vector3(0, 7.6, 0)
		lb.no_depth_test = true
		beacon.add_child(lb)
		root3d.add_child(beacon)
	beacon.visible = _flat(main._player_pos(), p) > 4.0
	beacon.global_position = _ground(p)


func _ensure_spirit() -> void:
	if bell_spirit or root3d == null:
		return
	bell_spirit = Node3D.new()
	bell_spirit.name = "Дзвіночок"
	var gold := Util.mat(Color(1.0, 0.8, 0.3), 0.3, 0.6, Color(1.0, 0.75, 0.3), 1.6)
	bell_spirit.add_child(Util.cyl(0.05, 0.14, 0.18, gold, Vector3(0, 0, 0)))      # дзвоник
	bell_spirit.add_child(Util.sphere(0.06, gold, Vector3(0, 0.12, 0)))
	bell_spirit.add_child(Util.sphere(0.035, gold, Vector3(0, -0.11, 0)))          # язичок
	var wing := Util.mat(Color(1, 1, 1, 0.6), 0.2, 0.0, Color(1, 0.95, 0.8), 0.8)
	wing.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bell_spirit.add_child(Util.box(Vector3(0.22, 0.01, 0.09), wing, Vector3(-0.15, 0.06, 0), Vector3(0, 0, 0.4)))
	bell_spirit.add_child(Util.box(Vector3(0.22, 0.01, 0.09), wing, Vector3(0.15, 0.06, 0), Vector3(0, 0, -0.4)))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.85, 0.5)
	l.light_energy = 0.9
	l.omni_range = 3.0
	bell_spirit.add_child(l)
	root3d.add_child(bell_spirit)
	if main:
		bell_spirit.global_position = main._player_pos() + Vector3(0.7, 1.7, 0.5)


func _make_item(kind: String) -> Node3D:
	var n := Node3D.new()
	var glow := Color(1.0, 0.9, 0.5)
	match kind:
		"egg":
			var m := Util.mat(Color(0.97, 0.93, 0.85), 0.5, 0.0, Color(1, 0.95, 0.8), 0.5)
			n.add_child(Util.sphere(0.07, m, Vector3.ZERO, Vector3(1, 1.3, 1)))
		"gear", "cog":
			var m := Util.mat(Color(0.85, 0.5, 0.25), 0.35, 0.8, Color(0.9, 0.5, 0.2), 1.0)
			n.add_child(Util.cyl(0.14, 0.14, 0.04, m, Vector3.ZERO, Vector3(PI / 2, 0, 0)))
			for i in 8:
				var a := TAU * i / 8.0
				n.add_child(Util.box(Vector3(0.05, 0.05, 0.04), m, Vector3(cos(a) * 0.16, sin(a) * 0.16, 0), Vector3(0, 0, a)))
			glow = Color(1.0, 0.6, 0.3)
		"flower":
			var st_m := Util.mat(Color(0.3, 0.6, 0.25))
			n.add_child(Util.cyl(0.01, 0.01, 0.3, st_m, Vector3(0, -0.15, 0)))
			var pm := Util.mat(Color(0.95, 0.4, 0.6), 0.5, 0.0, Color(0.9, 0.3, 0.5), 0.6)
			for i in 5:
				var a := TAU * i / 5.0
				n.add_child(Util.sphere(0.04, pm, Vector3(cos(a) * 0.05, 0.02, sin(a) * 0.05)))
			n.add_child(Util.sphere(0.03, Util.mat(Color(1, 0.85, 0.2)), Vector3(0, 0.03, 0)))
			glow = Color(1.0, 0.6, 0.8)
		"scrap", "page":
			var m := Util.mat(Color(0.95, 0.92, 0.8), 0.8, 0.0, Color(1, 1, 0.9), 0.6)
			n.add_child(Util.box(Vector3(0.18, 0.01, 0.13) if kind == "scrap" else Vector3(0.2, 0.02, 0.27), m, Vector3.ZERO, Vector3(0.6, 0, 0.2)))
		"glasses":
			var m := Util.mat(Color(0.3, 0.25, 0.2), 0.4, 0.5, Color(0.8, 0.9, 1.0), 0.6)
			n.add_child(Util.cyl(0.04, 0.04, 0.01, m, Vector3(-0.05, 0, 0), Vector3(PI / 2, 0, 0)))
			n.add_child(Util.cyl(0.04, 0.04, 0.01, m, Vector3(0.05, 0, 0), Vector3(PI / 2, 0, 0)))
		"ore":
			var m := Util.mat(Color(0.35, 0.3, 0.3), 0.9, 0.3, Color(0.8, 0.45, 0.2), 0.7)
			n.add_child(Util.sphere(0.12, m, Vector3.ZERO, Vector3(1.2, 0.8, 1)))
			glow = Color(1.0, 0.55, 0.25)
		"shoe":
			var m := Util.mat(Color(0.45, 0.45, 0.48), 0.4, 0.9, Color(0.8, 0.8, 0.9), 0.5)
			for i in 7:
				var a := PI * 0.15 + PI * 1.7 * i / 6.0
				n.add_child(Util.box(Vector3(0.05, 0.03, 0.03), m, Vector3(cos(a) * 0.1, 0, sin(a) * 0.1), Vector3(0, -a, 0)))
		_:
			n.add_child(Util.sphere(0.1, Util.mat(glow, 0.5, 0.0, glow, 1.0)))
	var l := OmniLight3D.new()
	l.light_color = glow
	l.light_energy = 0.6
	l.omni_range = 1.6
	n.add_child(l)
	var spark := Util.mat(Color(glow, 0.35), 0.5, 0.0, glow, 1.2)
	spark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var halo := Util.sphere(0.22, spark)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(halo)
	return n


func _make_runner(kind: String) -> Node3D:
	## Заводні слуги Годинникаря (поки що прості фігури; потім — моделі з Meshy).
	var n := Node3D.new()
	var body := Node3D.new()
	n.add_child(body)
	var cu := Util.mat(Color(0.8, 0.5, 0.25), 0.35, 0.85)
	var dk := Util.mat(Color(0.25, 0.2, 0.18), 0.5, 0.6)
	var s := 1.0 if kind == "dog" else 0.45
	body.add_child(Util.capsule(0.16 * s, 0.6 * s, cu, Vector3(0, 0.32 * s, 0), Vector3(PI / 2, 0, 0)))      # тулуб
	body.add_child(Util.sphere(0.13 * s, cu, Vector3(0, 0.45 * s, 0.33 * s)))                                # голова
	body.add_child(Util.sphere(0.03 * s, dk, Vector3(-0.06 * s, 0.5 * s, 0.44 * s)))
	body.add_child(Util.sphere(0.03 * s, dk, Vector3(0.06 * s, 0.5 * s, 0.44 * s)))
	for x in [-0.1, 0.1]:
		for z in [-0.18, 0.18]:
			body.add_child(Util.cyl(0.03 * s, 0.03 * s, 0.2 * s, dk, Vector3(x * s, 0.1 * s, z * s)))
	var key := Util.cyl(0.015 * s, 0.015 * s, 0.14 * s, dk, Vector3(0, 0.55 * s, -0.05 * s))                 # ключ заводу
	body.add_child(key)
	body.add_child(Util.box(Vector3(0.16 * s, 0.08 * s, 0.02 * s), dk, Vector3(0, 0.64 * s, -0.05 * s)))
	if kind == "dog":
		body.add_child(Util.box(Vector3(0.18, 0.02, 0.12), Util.mat(Color(0.95, 0.92, 0.8)), Vector3(0, 0.42, 0.5)))   # креслення в зубах
	else:
		body.add_child(Util.box(Vector3(0.09, 0.06, 0.03), Util.mat(Color(0.55, 0.25, 0.3)), Vector3(0, 0.2, 0.28)))  # гаманець
	var lb := Label3D.new()
	lb.text = "Заводний пес" if kind == "dog" else "Заводна мишка"
	lb.font_size = 40
	lb.outline_size = 10
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.position = Vector3(0, 0.9 * s + 0.3, 0)
	lb.no_depth_test = true
	n.add_child(lb)
	return n


func map_markers() -> Array:
	var out: Array = []
	if not started() or main == null:
		return out
	for m in active_missions():
		var p := _mission_point(m)
		if p != Vector3.INF:
			out.append([("★ " if m.get("main", false) else "○ ") + String(m["short"]), p,
				Color(1.0, 0.75, 0.1) if m.get("main", false) else Color(0.6, 0.5, 0.95)])
	return out


# ------------------------------------------------------------------ діалоги, звук
const FACES := {"Ніка": "girl", "Бабуся Галя": "granny", "Дідусь Петро": "grandpa", "Beep": "beep", "Тарасик": "kid"}


func _say(lines: Array, then := Callable()) -> void:
	if main == null or main.hud == null or lines.is_empty():
		if then.is_valid():
			then.call()
		return
	for i in lines.size():
		var who: String = lines[i][0]
		var tex: Texture2D = null
		if FACES.has(who):
			var f := "res://assets/ui/%s.png" % FACES[who]
			tex = load(f) if ResourceLoader.exists(f) else null
		main.hud.show_dialog(who, lines[i][1], tex, then if i == lines.size() - 1 else Callable(), tex != null)


func _audio(id: String, db := 0.0, pitch := 1.0) -> void:
	if main and main.get("audio"):
		main.audio.play(id, db, pitch)


func ui_open() -> bool:
	return ui != null and is_instance_valid(ui) and ui.blocking()


func reset_story() -> void:
	Game.state["story"] = {}
	for id in items.keys():
		_clear_items(id)
	for id in runners.keys():
		_clear_runner(id)
	if bell_spirit:
		bell_spirit.queue_free()
		bell_spirit = null
	_near.clear()
	Game.save_game()
	changed.emit()
