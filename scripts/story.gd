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
var _watch := {}                 # id місії стелсу → [вартові]
var _rings := {}                 # id перегонів → {nodes, i, left}
var _rides := {}                 # id поїздки → {node, path, k}
var _fx: Node3D = null           # погода рівня: сніг, повінь, гроза…
var _fx_kind := ""
var zone: Node3D = null          # підземне царство (печери й заводне місто) — окрема місцина під куполом
const ZONE_C := Vector3(240.0, 0, 20.0)
const ZONE_R := 46.0
var _need_t := 0.0
var _props := {}
var _cranes := {}                # id місії → автокран: вузли, вантажі, стан
var _crane_on := ""              # місія, на крані якої зараз працює Ніка                 # індекс у Data.PROPS → вузол
var _thunder_t := 8.0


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


func chapter_index(li: int) -> int:
	var k := 0
	for i in Data.CHAPTERS.size():
		if li >= int(Data.CHAPTERS[i]["from"]):
			k = i
	return k


func chapter() -> Dictionary:
	return Data.CHAPTERS[chapter_index(mini(int(st()["level"]), Data.LEVELS.size() - 1))]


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
	_apply_fx()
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
	if m.has("tp"):
		teleport(target(m["tp"]))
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
	var old_ch := chapter_index(int(s["level"]))
	s["level"] = int(s["level"]) + 1
	Game.save_game()
	_apply_fx()
	if ui:
		ui.banner("Рівень %d пройдено!" % int(lv["n"]), "★".repeat(stars) + "☆".repeat(3 - stars) + "   +%d ●" % int(lv.get("reward", 20)))
	_say(lv.get("outro", []), func():
		var ch_end: Array = Data.CHAPTERS[old_ch].get("end", []) if old_ch != chapter_index(int(s["level"])) or chapter_done() else []
		if chapter_done():
			_say(ch_end)
			_sync_world()
			changed.emit()
		else:
			if not ch_end.is_empty():
				_say(ch_end)
				if ui:
					ui.banner(Data.CHAPTERS[old_ch]["title"], "Розділ пройдено!")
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
	if not _frozen.is_empty() and not main.hud.dialog_open():
		_unfreeze()
	for cid in _cranes:
		_crane_anim(_cranes[cid], delta)
	_acc += delta
	if _acc < 0.2:
		return
	var dt := _acc
	_acc = 0.0
	if _busy or (main.hud and main.hud.dialog_open()):
		return
	if _resume:
		if main.get("_ctl_girl"):                 # героя вже вибрано, гра йде
			_resume = false
			_resume_level()
		return
	var me: Vector3 = main._player_pos()
	_check_exit(me)
	if ui:
		ui.crane_offer(false, "")
	for m in active_missions():
		var id: String = m["id"]
		match String(m["kind"]):
			"talk":
				var p := target(m["target"])
				if p != Vector3.INF and _flat(me, p) < float(m.get("r", REACH)):
					if not _need_ok(m):
						_need_hint(m)
						continue
					_busy = true
					_say(m.get("lines", []), func():
						_busy = false
						complete(m))
					return
			"stealth":
				_run_stealth(m, me)
			"race":
				_run_race(m, me)
			"choice":
				var p := Vector3.INF if String(m.get("target", "")) == "" else target(m["target"])
				var near := p == Vector3.INF or _flat(me, p) < float(m.get("r", REACH))
				if near and not _near.get(id, false) and ui and not ui.puzzle_open():
					_near[id] = true
					ui.open_choice(m["q"], m["options"], func(i: int):
						if i == int(m["correct"]):
							complete(m)
						else:
							_say([m.get("wrong", ["Дзвіночок", "Хм… Подумай ще раз!"])], func(): _near.erase(id)))
				elif not near and p != Vector3.INF:
					_near.erase(id)
			"ride":
				if not _rides.has(id):
					var p := target(m["target"])
					if p != Vector3.INF and _flat(me, p) < float(m.get("r", REACH)):
						_start_ride(m)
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
					if is_instance_valid(n) and n.visible and _flat(me, n.global_position) < PICK_R * float(m.get("pick", 1.0)):
						if not _need_ok(m):
							_need_hint(m)
							break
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
			"crane":
				_run_crane(m, me, dt)
	_update_beacon()


func retry_puzzle(mid: String) -> void:
	_near.erase(mid)


# ------------------------------------------------------------------ цілі у світі
func target(key: String) -> Vector3:
	if main == null:
		return Vector3.INF
	var w = main.world
	var bz = w.outer.bazaar if w and w.outer else null
	if key.begins_with("zone:"):
		_ensure_zone()
		return ZONE_C + (Data.ZONE_SPOTS.get(key.substr(5), Vector3.ZERO) as Vector3)
	if key.begins_with("p:"):
		var xz := key.substr(2).split(",")
		return Vector3(float(xz[0]), 0, float(xz[1]))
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
		"forester":
			if bz and bz.forester and bz.forester.holder and is_instance_valid(bz.forester.holder):
				return (bz.forester.holder as Node3D).global_transform * Vector3(1.455, 0, 7.0)
			return Vector3(-26.0, 0, -380.0)
		"den":
			return Vector3(-26.0, 0, -424.0)
		"swamp":
			return Vector3(-36.0, 0, -398.0)
		"oak":
			return Vector3(-52.0, 0, -372.0)
		"north_path":
			return Vector3(-30.0, 0, -312.0)
		"mill":
			return Vector3(-82.0, 0, -50.0) + Vector3(0.4472136, 0, 0.8944272) * 9.0
		"river":
			return Vector3(-58.0, 0, 102.0)
		"river_end":
			return Vector3(46.0, 0, 102.0)
		"pond":
			return Vector3(-70.0, 0, 46.5)
		"village":
			return Vector3(0.0, 0, 60.0)
		"meadow":
			return Vector3(36.0, 0, 84.0)
		"east_forest":
			return Vector3(122.0, 0, -18.0)
		"hill_w":
			return Vector3(-82.0, 0, -50.0)
		"airfield":
			return Vector3(-205.0, 0, 68.0)
		"plow":
			return Vector3(85.0, 0, -8.0)
		"clinic":
			return Vector3(-16.05, 0, 120.2)              # медпункт (clinic.gd: C + PATH_END) — біля дороги перед ґанком
		"grandpa":
			var gp = main.get("grandpa")
			if gp and is_instance_valid(gp) and gp.visible and not bool(gp.get("at_home")):
				return gp.global_position
			return w.HOUSE_POS + Vector3(2.0, 0, 4.0)
		"heli":
			var h = main.get("heli")
			return (h as Node3D).global_position if h else Vector3.INF
		"church_front":                            # перед церквою, 11 м від дверей (тут стає автокран)
			var cp := target("church")
			if cp == Vector3.INF or bz == null:
				return Vector3.INF
			for b in bz.buildings:
				if b["kind"] == "church":
					var c: Vector3 = bz.building_center(b)
					var out := cp - c
					out.y = 0.0
					return cp + out.normalized() * 9.0
			return Vector3.INF
		"church_road":                             # дорога перед церквою: сюди доїжджає трактор (у хвіртку він не проходить), а за нею стає автокран
			var cp2 := target("church")
			var cf := target("church_front")
			if cp2 == Vector3.INF or cf == Vector3.INF:
				return Vector3.INF
			return cf + (cf - cp2).normalized() * 16.0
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
	var old_pp: Callable = main.hud.place_provider
	main.hud.place_provider = func():              # під куполом — своя назва місця
		return "Підземне царство" if in_zone() else (old_pp.call() if old_pp.is_valid() else "")
	_build_clock_stall()
	_apply_fx()
	_sync_world()
	if spirit_on():
		_ensure_spirit()
	_resume = started()
	changed.emit()


var _resume := false                    # гру відкрито знову посеред сюжету — перевірити, чи рівень не завис


func _resume_level() -> void:
	## Гру закрили під час розмови: усі основні місії вже зроблено, а рівень не перемкнувся (або його вступ не показано).
	if chapter_done() or level().is_empty():
		return
	var shown: Dictionary = st().get("shown", {})
	for m in level()["missions"]:
		if shown.get(m["id"], false) or is_done(m["id"]):
			_check_level()
			return
	_level_intro()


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
		elif m["kind"] == "stealth" and not _watch.has(id):
			var base := target(m["target"])
			if base == Vector3.INF:
				continue
			var ws: Array = []
			for wd in m["watchers"]:
				var wn := _make_watcher(String(m.get("watcher", "owl")))
				root3d.add_child(wn)
				wn.global_position = _ground(base + (wd[0] as Vector3))
				wn.set_meta("yaw0", deg_to_rad(float(wd[1])))
				wn.set_meta("sweep", deg_to_rad(float(wd[2])))
				wn.set_meta("ph", randf() * TAU)
				ws.append(wn)
			_watch[id] = ws
		elif m["kind"] == "race" and not _rings.has(id):
			var base := target(m["target"])
			if base == Vector3.INF:
				continue
			var rn: Array = []
			for o in m["points"]:
				var ring := _make_ring(float(m.get("ring_h", 0.0)))
				root3d.add_child(ring)
				ring.global_position = _ground(_off(m, base, o))
				ring.visible = false
				rn.append(ring)
			_rings[id] = {"nodes": rn, "i": 0, "left": float(m.get("time", 90.0)), "on": false}
		elif m["kind"] == "crane" and not _cranes.has(id):
			_setup_crane(m)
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
			runners[id] = {"node": r, "path": path, "i": 1, "wait": 0.0, "fleeing": false, "m": m}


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


func _clear_extra(id: String) -> void:
	for n in _watch.get(id, []):
		if is_instance_valid(n):
			n.queue_free()
	_watch.erase(id)
	if _rings.has(id):
		for n in _rings[id]["nodes"]:
			if is_instance_valid(n):
				n.queue_free()
		_rings.erase(id)
	if _cranes.has(id):
		var cr: Dictionary = _cranes[id]
		for k in ["node", "zone", "rope"]:
			if cr.get(k) and is_instance_valid(cr[k]):
				(cr[k] as Node).queue_free()
		for c in cr["cargo"]:
			if is_instance_valid(c) and not bool((c as Node3D).get_meta("placed", false)):
				(c as Node).queue_free()
		if _crane_on == id:
			_crane_exit()
		_cranes.erase(id)
	if _rides.has(id):
		var rn: Node3D = _rides[id]["node"]
		if is_instance_valid(rn):
			rn.queue_free()
		_rides.erase(id)


func _clear_items(id: String) -> void:
	_clear_extra(id)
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
	if d < CATCH_R * float(m.get("pick", 1.0)) and r.get("cool", 0.0) <= 0.0:
		if not _need_ok(m):
			_need_hint(m)
			return
		var hits := int(m.get("hits", 1))
		r["got"] = int(r.get("got", 0)) + 1
		if r["got"] < hits:
			_audio("metal_drop", -2.0, 0.8)
			if ui:
				ui.toast("Влучила! Ще %d" % (hits - int(r["got"])), 2.0)
			var lines: Array = m.get("hit_lines", [])
			if r["got"] - 1 < lines.size():
				_busy = true
				_say([lines[r["got"] - 1]], func(): _busy = false)
			r["cool"] = 2.5
			r["speed"] = float(r.get("speed", RUNNER_SPEED)) + 0.25
			var path: Array = r["path"]
			r["i"] = (int(r["i"]) + path.size() / 2) % path.size()
			n.global_position = _ground(path[r["i"]])
			return
		_busy = true
		complete(m)
		return
	if r.get("cool", 0.0) > 0.0:
		r["cool"] -= dt
	# далеко — втікач чекає, озирається; близько — тікає далі колом
	r["fleeing"] = d < float(m.get("wake", 14.0))
	if not r["fleeing"]:
		return
	if r["wait"] > 0.0:
		r["wait"] -= dt
		return
	var path: Array = r["path"]
	var goal: Vector3 = path[r["i"]]
	var to := goal - n.global_position
	to.y = 0.0
	var step := float(r.get("speed", float(m.get("speed", RUNNER_SPEED)))) * dt
	if to.length() <= step:
		n.global_position = _ground(goal)
		r["i"] = (int(r["i"]) + 1) % path.size()
		r["wait"] = 0.9                       # на кожному розі зупиняється — можна наздогнати
	else:
		var np := n.global_position + to.normalized() * step
		n.global_position = _ground(np)
		n.rotation.y = atan2(to.x, to.z)


func _anim(delta: float) -> void:
	for pi in _props:                                  # Годинникар розмовляє, коли герой поруч (і поки відкрита розмова)
		var pn = _props[pi]
		if is_instance_valid(pn) and (pn as Node).has_meta("talk_ap") and main:
			var ap: AnimationPlayer = pn.get_meta("talk_ap")
			var near := _flat(main._player_pos(), (pn as Node3D).global_position) < 6.0
			var want := ("Talk_Passionately" if main.hud.dialog_open() else "Stand_and_Chat") if near else "Idle_3"
			if ap.current_animation != want:
				ap.play(want, 0.4)
	for id in items:
		for n in items[id]:
			if is_instance_valid(n) and n.visible:
				n.rotation.y += delta * 1.6
	for id in runners:
		var n: Node3D = runners[id]["node"]
		if is_instance_valid(n) and n.get_child_count() > 0:
			var body := n.get_child(0) as Node3D
			var run: bool = runners[id]["fleeing"]
			var big: bool = runners[id]["m"].get("runner", "") in ["bear", "serpent"]
			var fq := 5.0 if big else 12.0                 # великі ступають повільніше й важче
			body.position.y = absf(sin(_t * fq)) * (0.12 if big else 0.05) if run else 0.0
			body.rotation.z = sin(_t * fq) * (0.05 if big else 0.08) if run else 0.0
			body.rotation.x = sin(_t * fq * 2.0) * 0.03 if run else 0.0
	for id in _watch:
		for wn in _watch[id]:
			if is_instance_valid(wn):
				var head := wn.get_child(0) as Node3D
				head.rotation.y = float(wn.get_meta("yaw0")) + sin(_t * 0.7 + float(wn.get_meta("ph"))) * float(wn.get_meta("sweep"))
	for id in _rings:
		for rn in _rings[id]["nodes"]:
			if is_instance_valid(rn) and rn.visible:
				rn.rotation.y += delta * 1.2
	for id in _rides.keys():
		_ride_tick(id, delta)
	if _fx and is_instance_valid(_fx) and main:
		_fx.global_position = Vector3(main._player_pos().x, 0, main._player_pos().z) if _fx_kind in ["winter", "storm"] else _fx.global_position
		if _fx_kind == "storm":
			_thunder_t -= delta
			if _thunder_t <= 0.0:
				_thunder_t = randf_range(9.0, 18.0)
				_audio("thunder", -6.0)
	if _need_t > 0.0:
		_need_t -= delta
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
		"race":
			if _rings.has(m["id"]):
				var rr: Dictionary = _rings[m["id"]]
				if not rr["on"]:
					return target(m["target"])
				return (rr["nodes"][rr["i"]] as Node3D).global_position
		"stealth":
			return _off(m, target(m["target"]), m.get("goal", Vector3.ZERO))
		"crane":
			if _cranes.has(m["id"]) and _crane_on != m["id"]:
				return (_cranes[m["id"]]["node"] as Node3D).global_position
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
	var mf := _model("story_fairy", 0.34)
	if mf:
		bell_spirit.add_child(mf)
		mf.position.y = -0.17
		var lf := OmniLight3D.new()
		lf.light_color = Color(1.0, 0.85, 0.5)
		lf.light_energy = 0.9
		lf.omni_range = 3.0
		bell_spirit.add_child(lf)
		root3d.add_child(bell_spirit)
		if main:
			bell_spirit.global_position = main._player_pos() + Vector3(0.7, 1.7, 0.5)
		return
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
		"crystal":
			var c := Color(0.5, 0.85, 1.0)
			var mc := _model("story_crystal", 0.35, "y", 0.0, 0.8)
			if mc:
				n.add_child(mc)
				mc.position.y = -0.2
			else:
				n.add_child(Util.cyl(0.01, 0.08, 0.3, Util.mat(c, 0.1, 0.1, c, 2.0)))
			glow = c
		"berry":
			var m := Util.mat(Color(0.6, 0.1, 0.2), 0.4, 0.0, Color(0.6, 0.1, 0.2), 0.4)
			for i in 5:
				n.add_child(Util.sphere(0.03, m, Vector3(cos(i * 1.3) * 0.04, i * 0.01, sin(i * 1.3) * 0.04)))
		"mushroom":
			n.add_child(Util.cyl(0.025, 0.03, 0.1, Util.mat(Color(0.95, 0.92, 0.85)), Vector3(0, -0.05, 0)))
			n.add_child(Util.sphere(0.08, Util.mat(Color(0.6, 0.35, 0.15)), Vector3(0, 0.02, 0), Vector3(1, 0.5, 1)))
		"firewood", "log":
			var m := Util.mat(Color(0.5, 0.32, 0.18), 0.9)
			for i in 3:
				n.add_child(Util.cyl(0.06, 0.06, 0.5, m, Vector3(-0.07 + i * 0.07, i % 2 * 0.06, 0), Vector3(0, 0, PI / 2)))
		"animal":
			n.add_child(Util.sphere(0.18, Util.mat(Color(0.95, 0.95, 0.9)), Vector3.ZERO, Vector3(1, 0.8, 1.3)))
			n.add_child(Util.sphere(0.09, Util.mat(Color(0.95, 0.95, 0.9)), Vector3(0, 0.15, 0.2)))
			n.add_child(Util.box(Vector3(0.04, 0.05, 0.06), Util.mat(Color(1, 0.6, 0.1)), Vector3(0, 0.14, 0.3)))
			glow = Color(1, 1, 0.8)
		"beacon":
			var m := Util.mat(Color(0.45, 0.3, 0.18), 0.9)
			n.add_child(Util.cyl(0.05, 0.4, 0.8, m))
			n.add_child(Util.sphere(0.2, Util.mat(Color(1, 0.6, 0.2), 0.5, 0.0, Color(1, 0.5, 0.1), 2.0), Vector3(0, 0.5, 0)))
			glow = Color(1, 0.6, 0.2)
		"sandbag":
			n.add_child(Util.sphere(0.2, Util.mat(Color(0.75, 0.65, 0.45), 0.9), Vector3.ZERO, Vector3(1.4, 0.6, 1.0)))
		"copper":
			var m := Util.mat(Color(0.8, 0.5, 0.25), 0.3, 0.9)
			n.add_child(Util.cyl(0.12, 0.08, 0.2, m))
			n.add_child(Util.box(Vector3(0.04, 0.04, 0.18), m, Vector3(0, 0.05, 0.12)))
			glow = Color(1, 0.65, 0.3)
		"bellpiece":
			var m := Util.mat(Color(0.75, 0.55, 0.25), 0.3, 0.9, Color(0.9, 0.6, 0.2), 0.8)
			n.add_child(Util.cyl(0.1, 0.22, 0.2, m, Vector3.ZERO, Vector3(0.4, 0, 0.3)))
			glow = Color(1, 0.7, 0.3)
		"fern":
			var m := Util.mat(Color(1, 0.4, 0.3), 0.3, 0.0, Color(1, 0.3, 0.2), 3.0)
			for i in 5:
				var a := TAU * i / 5.0
				n.add_child(Util.sphere(0.07, m, Vector3(cos(a) * 0.09, 0.05, sin(a) * 0.09)))
			n.add_child(Util.sphere(0.05, Util.mat(Color(1, 1, 0.6), 0.3, 0.0, Color(1, 1, 0.5), 3.0), Vector3(0, 0.07, 0)))
			glow = Color(1, 0.4, 0.3)
		"firefly":
			n.add_child(Util.sphere(0.05, Util.mat(Color(0.8, 1, 0.4), 0.3, 0.0, Color(0.8, 1, 0.3), 4.0)))
			glow = Color(0.8, 1.0, 0.4)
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
	var s: float = {"dog": 1.0, "bear": 2.6, "serpent": 2.2, "mouse": 0.45}.get(kind, 0.45)
	# моделі з Meshy: [довжина, м; вісь довжини; поворот, щоб голова дивилась уперед (+Z)]
	var spec: Array = {"mouse": [0.6, "z", 0.0], "dog": [1.1, "realx", PI / 2.0], "bear": [2.8, "realx", PI / 2.0],
		"serpent": [4.2, "z", 0.0]}.get(kind, [])
	var mm := _model("story_" + kind, spec[0], spec[1], spec[2]) if not spec.is_empty() else null
	if mm:                                         # заводна іграшка: їде рівно, лише підстрибує й хитається (як справжня заводна)
		body.add_child(mm)
		var lbm := Label3D.new()
		lbm.text = {"dog": "Заводний пес", "bear": "Заводний Ведмідь", "serpent": "Механічний Змій"}.get(kind, "Заводна мишка")
		lbm.font_size = 40
		lbm.outline_size = 10
		lbm.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbm.position = Vector3(0, {"dog": 1.2, "bear": 2.4, "serpent": 1.4}.get(kind, 0.75), 0)
		lbm.no_depth_test = true
		n.add_child(lbm)
		return n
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
	if kind == "serpent":
		for k in 6:                                # сегменти хвоста
			body.add_child(Util.sphere(0.13 * s * (1.0 - k * 0.12), cu, Vector3(0, 0.25 * s, (-0.35 - k * 0.22) * s)))
	if kind == "dog":
		body.add_child(Util.box(Vector3(0.18, 0.02, 0.12), Util.mat(Color(0.95, 0.92, 0.8)), Vector3(0, 0.42, 0.5)))   # креслення в зубах
	elif kind == "mouse":
		body.add_child(Util.box(Vector3(0.09, 0.06, 0.03), Util.mat(Color(0.55, 0.25, 0.3)), Vector3(0, 0.2, 0.28)))  # гаманець
	var lb := Label3D.new()
	lb.text = {"dog": "Заводний пес", "bear": "Заводний Ведмідь", "serpent": "Механічний Змій", "mouse": "Заводна мишка"}.get(kind, "Заводна мишка")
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


# ------------------------------------------------------------------ герой: ім'я й рід у текстах
## У текстах сюжету: {ім'я} — ім'я героя, {ім'я_кл} — звертання (кличний відмінок),
## [жіноче|чоловіче] — слово за родом героя (Ніка й Карлі — дівчатка, Тимко й Стьопа — хлопці).
const HERO_NAMES := {"girl": ["Ніка", "Ніко"], "karli": ["Карлі", "Карлі"], "timko": ["Тимко", "Тимку"], "stopa": ["Стьопа", "Стьопо"]}
const HERO_GIRLS := ["girl", "karli"]
var _rx_gender: RegEx = null


func hero_id() -> String:
	var h = main.get("hero") if main else null
	return String(h) if h != null and HERO_NAMES.has(String(h)) else "girl"


func fx(text: String) -> String:
	var h := hero_id()
	var nm: Array = HERO_NAMES[h]
	var t := text.replace("{ім'я_кл}", nm[1]).replace("{ім'я}", nm[0])
	if _rx_gender == null:
		_rx_gender = RegEx.new()
		_rx_gender.compile("\\[([^\\[\\]|]*)\\|([^\\[\\]|]*)\\]")
	var girl := h in HERO_GIRLS
	var out := ""
	var at := 0
	for m in _rx_gender.search_all(t):
		out += t.substr(at, m.get_start() - at) + (m.get_string(1) if girl else m.get_string(2))
		at = m.get_end()
	return out + t.substr(at)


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
		main.hud.show_dialog(who, fx(String(lines[i][1])), tex, then if i == lines.size() - 1 else Callable(), tex != null)
	_freeze_near()


var _frozen: Array = []


func _freeze_near() -> void:
	## На час розмови персонажі поруч (до 6 м) зупиняються, обертаються до героя й розмовляють; герой — лицем до найближчого.
	if main == null or main.girl == null or not main.get("_ctl_girl"):
		return
	var me: Vector3 = main._player_pos()
	var near: Node3D = null
	var nd := INF
	for n in main.find_children("*", "Node3D", true, false):
		if not (n is Walker) or n == main.girl or n in _frozen or not (n as Node3D).is_visible_in_tree() or not n.is_processing():
			continue
		var st = n.get("seated")
		if st is String and st != "":
			continue
		var w := n as Node3D
		var d := _flat(me, w.global_position)
		if d > 6.0:
			continue
		w.set_process(false)
		w.set_physics_process(false)
		var dv := me - w.global_position
		w.rotation.y = atan2(dv.x, dv.z)
		var an: Dictionary = n.get("anims")
		n.play("talk" if String(an.get("talk", "")) != "" else "idle")
		_frozen.append(w)
		if d < nd:
			nd = d
			near = w
	if near and String(main.get("_mount_state")) == "":
		main._girl_face(near.global_position)


func _unfreeze() -> void:
	for w in _frozen:
		if is_instance_valid(w):
			(w as Node).set_process(true)
			(w as Node).set_physics_process(true)
	_frozen.clear()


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
	_apply_fx()
	Game.save_game()
	changed.emit()


# ------------------------------------------------------------------ транспорт, телепорт
var debug_ignore_need := false          # для автопрогону (tools/story_test.gd)


func _need_ok(m: Dictionary) -> bool:
	var need := String(m.get("need", ""))
	if need == "" or main == null or debug_ignore_need:
		return true
	return String(main.get("_mount_kind")) == need and String(main.get("_mount_state")) == "ride"


const NEED_NAMES := {"heli": "гелікоптері", "excavator": "екскаваторі", "tractor": "тракторі", "horse": "коні", "jeep": "джипі",
	"bike": "велосипеді", "combine": "комбайні", "car": "машині"}


func _need_hint(m: Dictionary) -> void:
	if _need_t > 0.0 or ui == null:
		return
	_need_t = 6.0
	ui.toast("Це треба зробити на %s!" % NEED_NAMES.get(String(m["need"]), String(m["need"])), 3.0)


func teleport(p: Vector3) -> void:
	if main == null or p == Vector3.INF:
		return
	if main.get("_ctl_girl") and main.girl:
		if String(main.get("_mount_state")) == "ride":
			main.dismount()
		main._girl_goal = Vector3.INF
		main._nika_put(_ground(p), main.girl.rotation.y)
	_audio("sparkle", -4.0, 0.7)


# ------------------------------------------------------------------ стелс: пройти повз вартових
const WATCH_R := 8.0
const WATCH_ANG := 0.5            # рад: півкут конуса огляду


func _run_stealth(m: Dictionary, me: Vector3) -> void:
	var id: String = m["id"]
	var base := target(m["target"])
	if base == Vector3.INF:
		return
	var goal := _off(m, base, m.get("goal", Vector3.ZERO))
	if _flat(me, goal) < REACH:
		_busy = true
		complete(m)
		return
	for wn in _watch.get(id, []):
		if not is_instance_valid(wn):
			continue
		var head := wn.get_child(0) as Node3D
		var to: Vector3 = me - (wn as Node3D).global_position
		to.y = 0.0
		if to.length() > WATCH_R or to.length() < 0.01:
			continue
		var fw := head.global_transform.basis.z
		fw.y = 0.0
		if fw.normalized().angle_to(to.normalized()) < WATCH_ANG:
			_audio("robot_beep", -2.0)
			if ui:
				ui.toast("Тебе помітили! Спробуй ще раз — ховайся, коли вартовий дивиться на тебе.", 3.5)
			teleport(_off(m, base, m.get("from", Vector3.ZERO)))
			return


func _make_watcher(kind: String) -> Node3D:
	## Заводний вартовий (сова на стовпчику або вартовий-механізм) із видимим конусом огляду.
	var n := Node3D.new()
	var head := Node3D.new()
	n.add_child(head)
	var cu := Util.mat(Color(0.75, 0.48, 0.25), 0.35, 0.85)
	var dk := Util.mat(Color(0.2, 0.17, 0.15), 0.5, 0.6)
	var h := 1.6 if kind == "owl" else 1.9
	var wm := _model("story_" + kind, 0.6 if kind == "owl" else 1.8)
	if wm and kind == "guard":
		h = 0.0                                    # вартовий стоїть на землі й обертається весь
	if h > 0.0:
		n.add_child(Util.cyl(0.06, 0.08, h, Util.mat(Color(0.35, 0.25, 0.15), 0.8), Vector3(0, h / 2.0, 0)))
	head.position = Vector3(0, h + 0.2, 0) if h > 0.0 else Vector3.ZERO
	if wm:
		head.add_child(wm)
		wm.position.y = -0.3 if kind == "owl" else 0.0
	else:
		head.add_child(Util.sphere(0.22 if kind == "owl" else 0.28, cu))
	var eye := Util.mat(Color(1, 0.3, 0.2), 0.3, 0.0, Color(1, 0.25, 0.1), 2.5)
	if wm == null:
		head.add_child(Util.sphere(0.06, eye, Vector3(-0.08, 0.05, 0.18)))
		head.add_child(Util.sphere(0.06, eye, Vector3(0.08, 0.05, 0.18)))
	if kind == "owl" and wm == null:
		head.add_child(Util.box(Vector3(0.06, 0.12, 0.04), dk, Vector3(-0.12, 0.22, 0), Vector3(0, 0, 0.3)))
		head.add_child(Util.box(Vector3(0.06, 0.12, 0.04), dk, Vector3(0.12, 0.22, 0), Vector3(0, 0, -0.3)))
	var cone_m := StandardMaterial3D.new()
	cone_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cone_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cone_m.albedo_color = Color(1.0, 0.35, 0.2, 0.18)
	cone_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = WATCH_R * tan(WATCH_ANG)
	cone.height = WATCH_R
	cone.radial_segments = 16
	var cm := MeshInstance3D.new()
	cm.mesh = cone
	cm.material_override = cone_m
	cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cm.rotation = Vector3(PI / 2, 0, 0)
	cm.position = Vector3(0, (-(h + 0.2) if h > 0.0 else 0.0) + 0.15, WATCH_R / 2.0)
	cm.scale = Vector3(1, 1, 0.08)
	head.add_child(cm)
	return n


# ------------------------------------------------------------------ перегони: кільця по черзі, на час
func _run_race(m: Dictionary, me: Vector3) -> void:
	var id: String = m["id"]
	if not _rings.has(id):
		return
	var rr: Dictionary = _rings[id]
	var nodes: Array = rr["nodes"]
	if not rr["on"]:
		var start := target(m["target"])
		if _flat(me, start) < REACH + 1.0:
			if not _need_ok(m):
				_need_hint(m)
				return
			rr["on"] = true
			rr["i"] = 0
			rr["left"] = float(m.get("time", 90.0))
			for k in nodes.size():
				(nodes[k] as Node3D).visible = k == 0
			_audio("question", -4.0)
			if ui:
				ui.toast("Старт! Пролети/проїдь усі кільця за %d с" % int(rr["left"]), 3.0)
		return
	rr["left"] = float(rr["left"]) - 0.2
	var cur: Node3D = nodes[rr["i"]]
	if _flat(me, cur.global_position) < 3.0:
		cur.visible = false
		rr["i"] = int(rr["i"]) + 1
		_audio("coin", -6.0, 1.0 + int(rr["i"]) * 0.05)
		if int(rr["i"]) >= nodes.size():
			_busy = true
			complete(m)
			return
		(nodes[rr["i"]] as Node3D).visible = true
	if ui and int(rr["left"] * 5) % 25 == 0:
		ui.toast("Кільце %d/%d · %d с" % [int(rr["i"]) + 1, nodes.size(), maxi(0, int(rr["left"]))], 1.2)
	if float(rr["left"]) <= 0.0:
		rr["on"] = false
		for n in nodes:
			(n as Node3D).visible = false
		if ui:
			ui.toast("Час вийшов! Повернись на старт і спробуй ще раз.", 3.5)


func _make_ring(h: float) -> Node3D:
	var n := Node3D.new()
	var m := Util.mat(Color(1.0, 0.8, 0.2), 0.3, 0.2, Color(1.0, 0.7, 0.2), 1.4)
	var t := TorusMesh.new()
	t.inner_radius = 1.6
	t.outer_radius = 1.9
	var mi := MeshInstance3D.new()
	mi.mesh = t
	mi.material_override = m
	mi.rotation = Vector3(PI / 2, 0, 0)
	mi.position = Vector3(0, 2.0 + h, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	return n


# ------------------------------------------------------------------ поїздка: пліт, вагонетка
func _start_ride(m: Dictionary) -> void:
	if main == null or not main.get("_ctl_girl") or main.girl == null:
		complete(m)
		return
	if String(main.get("_mount_state")) == "ride":
		main.dismount()
	var base := target(m["target"])
	var path: Array = []
	for o in m["path"]:
		path.append(_ground(_off(m, base, o)))
	var n := _make_vessel(String(m.get("vessel", "raft")))
	root3d.add_child(n)
	n.global_position = path[0]
	_rides[m["id"]] = {"node": n, "path": path, "k": 0.0, "m": m}
	_audio("page", -6.0)


func _ride_tick(id: String, delta: float) -> void:
	var r: Dictionary = _rides[id]
	var path: Array = r["path"]
	var n: Node3D = r["node"]
	if not is_instance_valid(n):
		_rides.erase(id)
		return
	var m: Dictionary = r["m"]
	var speed := float(m.get("speed", 4.0))
	var i := int(r["k"])
	if i >= path.size() - 1:
		_rides.erase(id)
		n.queue_free()
		teleport(path[path.size() - 1] + Vector3(0, 0, 0))
		complete(m)
		return
	var a: Vector3 = path[i]
	var b: Vector3 = path[i + 1]
	var seg := maxf(_flat(a, b), 0.01)
	r["k"] = float(r["k"]) + speed * delta / seg
	var f := float(r["k"]) - i
	var p := a.lerp(b, clampf(f, 0.0, 1.0))
	var y := float(m.get("y", 0.25))
	n.global_position = Vector3(p.x, p.y + y, p.z) + Vector3(0, sin(_t * 3.0) * 0.04, 0)
	n.rotation.y = atan2(b.x - a.x, b.z - a.z)
	if main and main.girl:
		main._nika_put(n.global_position + Vector3(0, float(n.get_meta("deck", 0.12)), 0), n.rotation.y)


func _make_vessel(kind: String) -> Node3D:
	var mv := _model("story_cart" if kind == "cart" else "story_raft", 1.6 if kind == "cart" else 2.7, "realx", PI / 2.0)
	if mv:
		mv.set_meta("deck", 0.55 if kind == "cart" else 0.22)     # на якій висоті стоїть Ніка
		return mv
	var n := Node3D.new()
	var wood := Util.mat(Color(0.5, 0.34, 0.2), 0.85)
	if kind == "cart":
		var iron := Util.mat(Color(0.3, 0.3, 0.32), 0.5, 0.8)
		n.add_child(Util.box(Vector3(1.0, 0.5, 1.4), iron, Vector3(0, 0.35, 0)))
		for x in [-0.45, 0.45]:
			for z in [-0.5, 0.5]:
				n.add_child(Util.cyl(0.15, 0.15, 0.08, iron, Vector3(x, 0.15, z), Vector3(0, 0, PI / 2)))
		n.add_child(Util.box(Vector3(0.9, 0.05, 1.3), wood, Vector3(0, 0.12, 0)))
	else:
		for i in 6:
			n.add_child(Util.cyl(0.11, 0.11, 2.4, wood, Vector3(-0.55 + i * 0.22, 0, 0), Vector3(PI / 2, 0, 0)))
		n.add_child(Util.box(Vector3(1.4, 0.06, 0.12), wood, Vector3(0, 0.1, 0.8)))
		n.add_child(Util.box(Vector3(1.4, 0.06, 0.12), wood, Vector3(0, 0.1, -0.8)))
		n.add_child(Util.cyl(0.03, 0.03, 2.6, wood, Vector3(0.5, 1.2, -0.6), Vector3(0.3, 0, 0)))   # жердина
	return n


# ------------------------------------------------------------------ погода й ефекти рівня
func _sync_props() -> void:
	if root3d == null:
		return
	var li := int(st()["level"]) if started() else -1
	for i in Data.PROPS.size():
		var pr: Array = Data.PROPS[i]
		var on := started() and li >= int(pr[0]) and (int(pr[1]) < 0 or li <= int(pr[1]))
		if on and not _props.has(i):
			var base := target(String(pr[3]))
			if base == Vector3.INF:
				continue
			var n := _make_prop(String(pr[2]))
			if n == null:
				continue
			root3d.add_child(n)
			n.global_position = _ground(base + (pr[4] as Vector3))
			n.rotation.y = deg_to_rad(float(pr[5]) if pr.size() > 5 else 0.0)
			_props[i] = n
		elif not on and _props.has(i):
			if is_instance_valid(_props[i]):
				_props[i].queue_free()
			_props.erase(i)


func _model(id: String, size: float, axis := "y", yaw := 0.0, glow := 0.0) -> Node3D:
	## Модель з Meshy (assets/models/<id>.glb) у вузлі-обгортці; null — якщо файлу нема (тоді лишається проста фігура).
	if not Models.exists(id) or root3d == null:
		return null
	var h := Models.spawn(root3d, id, size, axis)
	if h == null:
		return null
	root3d.remove_child(h)
	var m: Node3D = h.get_meta("model") if h.has_meta("model") else null
	if m and yaw != 0.0:
		m.rotation.y += yaw
	if glow > 0.0:                                 # кристали світяться власною текстурою
		for mi in h.find_children("*", "MeshInstance3D", true, false):
			var msh := (mi as MeshInstance3D).mesh
			for si in msh.get_surface_count():
				var sm := msh.surface_get_material(si) as StandardMaterial3D
				if sm:
					var nm := sm.duplicate() as StandardMaterial3D
					nm.emission_enabled = true
					nm.emission_texture = sm.albedo_texture
					nm.emission = Color(1, 1, 1)
					nm.emission_energy_multiplier = glow
					(mi as MeshInstance3D).set_surface_override_material(si, nm)
	for mi in h.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if glow > 0.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return h


func _make_prop(kind: String) -> Node3D:
	match kind:
		"whitewolf", "cub":
			var h := Models.spawn(root3d, "wolf", 0.95 if kind == "whitewolf" else 0.45)
			if h == null:
				return null
			root3d.remove_child(h)
			var white := Util.mat(Color(0.93, 0.93, 0.95), 0.8)
			if kind == "whitewolf":
				for mi in h.find_children("*", "MeshInstance3D", true, false):
					(mi as MeshInstance3D).material_override = white
			var ap := Models.anim_player(h)
			if ap:
				var a := Models.find_anim(ap, ["sit", "idle"])
				if a != "":
					Models.set_loop(ap, [a])
					ap.play(a)
			var lb := Label3D.new()
			lb.text = "Білий Вовк" if kind == "whitewolf" else "Вовченя"
			lb.font_size = 44
			lb.outline_size = 10
			lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lb.position = Vector3(0, 1.4 if kind == "whitewolf" else 0.8, 0)
			h.add_child(lb)
			return h
		"clockmaker":
			var h := _model("story_clockmaker", 1.85)           # Годинникар з Meshy: стоїть, а коли герой поруч — розмовляє
			if h:
				var ap := Models.anim_player(h)
				if ap:
					Models.set_loop(ap, ["Idle_3", "Talk_Passionately", "Stand_and_Chat"])
					ap.play("Idle_3")
					h.set_meta("talk_ap", ap)
			else:
				h = Models.spawn(root3d, "zakhar", 1.8)        # запасна: Захар у темному
				if h == null:
					return null
				root3d.remove_child(h)
				var dark := Util.mat(Color(0.28, 0.22, 0.3), 0.7, 0.2)
				for mi in h.find_children("*", "MeshInstance3D", true, false):
					(mi as MeshInstance3D).material_overlay = null
					(mi as MeshInstance3D).material_override = dark
			var lb := Label3D.new()
			lb.text = "Годинникар"
			lb.font_size = 44
			lb.outline_size = 10
			lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lb.position = Vector3(0, 2.3, 0)
			h.add_child(lb)
			return h
		"snowtower":
			var n := Node3D.new()
			var cu := Util.mat(Color(0.7, 0.45, 0.25), 0.35, 0.8)
			var ice := Util.mat(Color(0.8, 0.92, 1.0), 0.1, 0.1, Color(0.6, 0.85, 1.0), 1.2)
			n.add_child(Util.cyl(0.8, 1.4, 6.0, cu, Vector3(0, 3.0, 0)))
			n.add_child(Util.sphere(1.2, ice, Vector3(0, 6.6, 0)))
			for k in 4:
				n.add_child(Util.cyl(0.7, 0.7, 0.1, cu, Vector3(0, 1.5 + k * 1.2, 1.1), Vector3(PI / 2, 0, k * 0.5)))
			var sn := _particles(Color(1, 1, 1, 0.9), 300, Vector3(0, -1.0, 0), 0.05)
			sn.emission_box_extents = Vector3(6, 0.5, 6)
			sn.position = Vector3(0, 8, 0)
			n.add_child(sn)
			return n
		"bell":
			var mb := _model("story_bell", 1.3)
			if mb:
				return mb
			var n := Node3D.new()
			var br := Util.mat(Color(0.8, 0.6, 0.3), 0.25, 0.9, Color(0.6, 0.4, 0.1), 0.4)
			n.add_child(Util.cyl(0.25, 0.75, 1.1, br, Vector3(0, 0.55, 0)))
			n.add_child(Util.sphere(0.28, br, Vector3(0, 1.1, 0)))
			return n
	return null


func _apply_fx() -> void:
	_sync_props()
	var want := ""
	if started() and not chapter_done():
		want = String(level().get("fx", ""))
	if want == _fx_kind:
		return
	if _fx and is_instance_valid(_fx):
		_fx.queue_free()
	_fx = null
	_fx_kind = want
	if want == "" or root3d == null:
		return
	_fx = Node3D.new()
	_fx.name = "Погода"
	root3d.add_child(_fx)
	match want:
		"winter":
			_fx.add_child(_particles(Color(1, 1, 1, 0.95), 900, Vector3(0, -1.4, 0), 0.05))
			var snow := Util.mat(Color(0.95, 0.97, 1.0), 0.9)
			var drifts := Node3D.new()
			drifts.top_level = true
			_fx.add_child(drifts)
			var rng := RandomNumberGenerator.new()
			rng.seed = 7
			for i in 60:                     # кучугури снігу на подвір'ї та в селі
				var c := Vector3(rng.randf_range(-24, 12), 0, rng.randf_range(-16, 6)) if i < 25 else Vector3(rng.randf_range(-25, 25), 0, rng.randf_range(35, 85))
				var d := Util.sphere(1.0, snow, c, Vector3(rng.randf_range(0.8, 2.0), rng.randf_range(0.15, 0.35), rng.randf_range(0.8, 2.0)))
				d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				drifts.add_child(d)
		"flood":
			var wm := StandardMaterial3D.new()
			wm.albedo_color = Color(0.25, 0.45, 0.6, 0.7)
			wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			wm.roughness = 0.1
			wm.metallic = 0.3
			var pl := PlaneMesh.new()
			pl.size = Vector2(70, 46)
			var wmi := MeshInstance3D.new()
			wmi.mesh = pl
			wmi.material_override = wm
			wmi.top_level = true
			wmi.position = Vector3(0, 0.18, 62)                  # затоплене старе село біля річки
			wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_fx.add_child(wmi)
		"storm":
			_fx.add_child(_particles(Color(0.7, 0.8, 1.0, 0.6), 1400, Vector3(2.0, -14.0, 0), 0.02, Vector3(0.02, 0.5, 0.02)))
			_thunder_t = 3.0
		"kupala":
			var fire := Node3D.new()
			fire.top_level = true
			fire.position = _ground(target("meadow"))
			_fx.add_child(fire)
			var wood := Util.mat(Color(0.4, 0.26, 0.15), 0.9)
			for i in 6:
				var a := TAU * i / 6.0
				fire.add_child(Util.cyl(0.08, 0.1, 1.4, wood, Vector3(cos(a) * 0.3, 0.45, sin(a) * 0.3), Vector3(cos(a) * 0.45, 0, sin(a) * 0.45)))
			var fl := Util.mat(Color(1.0, 0.6, 0.15), 0.5, 0.0, Color(1.0, 0.5, 0.1), 3.0)
			fire.add_child(Util.sphere(0.45, fl, Vector3(0, 0.8, 0), Vector3(1, 1.6, 1)))
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.6, 0.3)
			l.light_energy = 2.5
			l.omni_range = 10.0
			l.position = Vector3(0, 1.4, 0)
			fire.add_child(l)


func _particles(col: Color, n: int, grav: Vector3, size: float, scl := Vector3.ONE) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = n
	p.lifetime = 4.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(18, 0.5, 18)
	p.position = Vector3(0, 12, 0)
	p.direction = Vector3(0, -1, 0)
	p.spread = 10.0
	p.gravity = grav
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.5
	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2.0
	p.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p.material_override = mat
	p.scale = scl
	p.local_coords = false
	return p


# ------------------------------------------------------------------ підземне царство під куполом
func _ensure_zone() -> void:
	if zone or root3d == null:
		return
	zone = Node3D.new()
	zone.name = "ПідземнеЦарство"
	root3d.add_child(zone)
	zone.global_position = ZONE_C
	var rock := Util.mat(Color(0.16, 0.13, 0.15), 0.95)
	var dome_m := StandardMaterial3D.new()
	dome_m.albedo_color = Color(0.07, 0.05, 0.08)
	dome_m.cull_mode = BaseMaterial3D.CULL_FRONT          # видно зсередини: темне склепіння замість неба
	dome_m.roughness = 1.0
	var dome := Util.sphere(ZONE_R + 6.0, dome_m, Vector3(0, -6.0, 0), Vector3(1, 0.55, 1))
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	zone.add_child(dome)
	var floor_m := Util.mat(Color(0.22, 0.19, 0.2), 0.95)
	var fl := Util.cyl(ZONE_R + 4.0, ZONE_R + 4.0, 0.06, floor_m, Vector3(0, 0.0, 0))
	zone.add_child(fl)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 70:                                   # скелі по краю й сталагміти
		var a := rng.randf() * TAU
		var r := rng.randf_range(ZONE_R - 6.0, ZONE_R + 2.0) if i < 45 else rng.randf_range(8.0, ZONE_R - 10.0)
		var hgt := rng.randf_range(2.5, 7.0) if i < 45 else rng.randf_range(0.8, 2.2)
		zone.add_child(Util.cyl(0.05, rng.randf_range(0.6, 2.2), hgt, rock, Vector3(cos(a) * r, hgt / 2.0, sin(a) * r)))
	var cols := [Color(0.4, 0.8, 1.0), Color(0.8, 0.45, 1.0), Color(0.4, 1.0, 0.6), Color(1.0, 0.6, 0.3)]
	for i in 26:                                   # кристали, що світяться
		var a := rng.randf() * TAU
		var r := rng.randf_range(10.0, ZONE_R - 4.0)
		var c: Color = cols[i % cols.size()]
		var cm := Util.mat(c, 0.2, 0.1, c, 2.2)
		var cp := Vector3(cos(a) * r, 0, sin(a) * r)
		var mz := _model("story_crystal", rng.randf_range(0.8, 2.0), "y", rng.randf() * TAU, 0.8)
		if mz:
			zone.add_child(mz)
			mz.position = cp
		for k in (0 if mz else 3):
			zone.add_child(Util.cyl(0.02, 0.18, rng.randf_range(0.6, 1.6), cm, cp + Vector3(rng.randf_range(-0.4, 0.4), 0.4, rng.randf_range(-0.4, 0.4)),
				Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))))
		if i % 3 == 0:
			var l := OmniLight3D.new()
			l.light_color = c
			l.light_energy = 1.5
			l.omni_range = 9.0
			l.position = cp + Vector3(0, 1.2, 0)
			zone.add_child(l)
	_zone_city()
	# вихід нагору — світна драбина біля входу
	var ex := Node3D.new()
	ex.position = Data.ZONE_SPOTS["exit"]
	zone.add_child(ex)
	var wood := Util.mat(Color(0.55, 0.4, 0.25), 0.8, 0.0, Color(0.9, 0.8, 0.5), 0.4)
	ex.add_child(Util.box(Vector3(0.08, 4.0, 0.08), wood, Vector3(-0.35, 2.0, 0)))
	ex.add_child(Util.box(Vector3(0.08, 4.0, 0.08), wood, Vector3(0.35, 2.0, 0)))
	for k in 8:
		ex.add_child(Util.box(Vector3(0.7, 0.06, 0.06), wood, Vector3(0, 0.3 + k * 0.5, 0)))
	var lb := Label3D.new()
	lb.text = "Нагору ↑"
	lb.font_size = 56
	lb.outline_size = 10
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.position = Vector3(0, 4.5, 0)
	ex.add_child(lb)
	var el := OmniLight3D.new()
	el.light_color = Color(1, 0.9, 0.6)
	el.light_energy = 2.0
	el.omni_range = 8.0
	el.position = Vector3(0, 3, 1)
	ex.add_child(el)


func _zone_city() -> void:
	## Заводне місто Годинникаря (схід купола), вежа часу (північ) і зала Серця (південь).
	var cu := Util.mat(Color(0.72, 0.45, 0.24), 0.35, 0.8)
	var br := Util.mat(Color(0.45, 0.3, 0.2), 0.7, 0.3)
	var dk := Util.mat(Color(0.22, 0.18, 0.16), 0.6, 0.6)
	var c: Vector3 = Data.ZONE_SPOTS["city"]
	for i in 9:
		var p := c + Vector3((i % 3 - 1) * 7.0, 0, (i / 3 - 1) * 7.0)
		var hh := 2.5 + (i % 4) * 0.8
		zone.add_child(Util.box(Vector3(3.2, hh, 3.2), br, p + Vector3(0, hh / 2.0, 0)))
		zone.add_child(Util.cyl(0.05, 2.0, 1.4, dk, p + Vector3(0, hh + 0.7, 0)))
		zone.add_child(Util.cyl(0.7, 0.7, 0.1, cu, p + Vector3(0, hh * 0.6, 1.66), Vector3(PI / 2, 0, 0)))
		var wl := OmniLight3D.new()
		wl.light_color = Color(1.0, 0.75, 0.4)
		wl.light_energy = 1.2
		wl.omni_range = 7.0
		wl.position = p + Vector3(0, 2.0, 2.4)
		zone.add_child(wl)
	var t: Vector3 = Data.ZONE_SPOTS["tower"]
	zone.add_child(Util.cyl(2.2, 3.0, 16.0, br, t + Vector3(0, 8.0, 0)))
	for k in 6:
		zone.add_child(Util.cyl(1.2 + (k % 2) * 0.6, 1.2 + (k % 2) * 0.6, 0.18, cu, t + Vector3(0, 2.5 + k * 2.2, 2.6 + (k % 2) * 0.3), Vector3(PI / 2, 0, k * 0.4)))
	var tl := OmniLight3D.new()
	tl.light_color = Color(1.0, 0.8, 0.5)
	tl.light_energy = 2.0
	tl.omni_range = 14.0
	tl.position = t + Vector3(0, 6, 5)
	zone.add_child(tl)
	var h: Vector3 = Data.ZONE_SPOTS["heart"]
	var hm := Util.mat(Color(0.55, 0.85, 1.0, 0.85), 0.05, 0.2, Color(0.4, 0.8, 1.0), 2.5)
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var heart := Util.sphere(1.3, hm, h + Vector3(0, 2.2, 0), Vector3(0.8, 1.4, 0.8))
	heart.name = "Серце"
	zone.add_child(heart)
	for k in 8:
		var a := TAU * k / 8.0
		zone.add_child(Util.cyl(0.15, 0.25, 1.0, dk, h + Vector3(cos(a) * 3.5, 0.5, sin(a) * 3.5)))
	var hl := OmniLight3D.new()
	hl.light_color = Color(0.5, 0.85, 1.0)
	hl.light_energy = 3.0
	hl.omni_range = 16.0
	hl.position = h + Vector3(0, 3, 0)
	zone.add_child(hl)


func in_zone() -> bool:
	return zone != null and main != null and _flat(main._player_pos(), ZONE_C) < ZONE_R + 6.0


func _check_exit(me: Vector3) -> void:
	if zone == null:
		return
	var ex: Vector3 = ZONE_C + (Data.ZONE_SPOTS["exit"] as Vector3)
	var d := _flat(me, ex)
	if d < 1.4 and _near.get("_exit_armed", false):
		_near.erase("_exit_armed")
		teleport(target("church"))
	elif d > 4.0 and _flat(me, ZONE_C) < ZONE_R:
		_near["_exit_armed"] = true


# ------------------------------------------------------------------ автокран (модель із Meshy, розрізана на шарніри)
## Поворотна частина, стріла (піднімається), висувна секція, гак на тросі. Керування — панель «Автокран» у story_ui.
const CRANE_LEN := 10.5           # м: довжина автокрана
const CRANE_SPEED := 6.0           # м/с: найбільша швидкість автокрана
const CRANE_BASE := 4.3            # м: відстань між передньою й задніми осями
const CRANE_WHEEL_R := 0.74        # м: радіус колеса
const CRANE_SLIDE := 0.33         # висув стріли, в одиницях моделі (×CRANE_LEN м)


func _setup_crane(m: Dictionary) -> void:
	var base := target(m["target"])
	if base != Vector3.INF:
		base += m.get("at", Vector3.ZERO) as Vector3
	if base == Vector3.INF or root3d == null or not Models.exists("story_crane"):
		return
	var h := Models.spawn(root3d, "story_crane", CRANE_LEN, "realx")
	if h == null:
		return
	h.global_position = _ground(base)
	h.rotation.y = deg_to_rad(float(m.get("yaw", 0.0)))
	var cr := {"node": h, "turn": h.find_child("Кран_Поворот", true, false), "boom": h.find_child("Кран_Стріла", true, false),
		"slide": h.find_child("Кран_Висув", true, false), "hook": h.find_child("Кран_Гак", true, false),
		"tip": h.find_child("Кран_Кінчик", true, false), "a_turn": 0.0, "a_boom": 0.0, "ext": 0.0, "rope": null,
		"len": 2.0, "held": null, "cargo": [], "got": 0,
		"chassis": h.find_child("Кран_Шасі", true, false), "wheels": [], "doors": [], "spd": 0.0, "steer": 0.0, "roll": 0.0,
		"door": 0.0, "door_t": 0.0}
	for w in h.find_children("Кран_Колесо_*", "", true, false):
		if not String(w.name).ends_with("_сітка"):
			cr["wheels"].append(w)
	for dn in ["Кран_Двері_Л", "Кран_Двері_П"]:
		cr["doors"].append(h.find_child(dn, true, false))
	if cr["chassis"]:                                # темна кабіна всередині, щоб у відчинені двері не було видно наскрізь
		(cr["chassis"] as Node3D).add_child(Util.box(Vector3(0.11, 0.13, 0.225), Util.mat(Color(0.08, 0.08, 0.1), 0.9), Vector3(-0.262, 0.02, 0)))
	var lb := Label3D.new()
	lb.text = "Автокран"
	lb.font_size = 56
	lb.outline_size = 10
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.position = Vector3(0, 0.45, 0)
	h.add_child(lb)
	var rope := MeshInstance3D.new()                 # трос: тонкий циліндр від кінчика стріли до гака
	var cm := CylinderMesh.new()
	cm.top_radius = 0.025
	cm.bottom_radius = 0.025
	cm.height = 1.0
	rope.mesh = cm
	rope.material_override = Util.mat(Color(0.15, 0.15, 0.15), 0.6, 0.5)
	root3d.add_child(rope)
	cr["rope"] = rope
	var turn: Node3D = cr["turn"]
	var tp := turn.global_position
	var basis := Basis(Vector3.UP, h.rotation.y)
	for o in m["cargo"]:                             # вантажі — біля крана
		var c := _make_cargo(String(m.get("load", "log")))
		root3d.add_child(c)
		c.global_position = _ground(tp + basis * (o as Vector3))
		cr["cargo"].append(c)
	var dz: Vector3 = target(m["drop_target"]) if m.has("drop_target") else tp + basis * (m["drop"] as Vector3)
	var ring := _make_ring(0.0)
	ring.scale = Vector3(1.2, 1.2, 1.2)
	root3d.add_child(ring)
	ring.global_position = _ground(dz) + Vector3(0, float(m.get("drop_h", 0.0)) - 1.6, 0)
	ring.rotation.x = PI / 2.0 if float(m.get("drop_h", 0.0)) < 1.0 else 0.0
	cr["zone"] = ring
	cr["drop"] = _ground(dz)
	_cranes[m["id"]] = cr
	_crane_pose(cr)


func _make_cargo(kind: String) -> Node3D:
	var n := Node3D.new()
	match kind:
		"bell":
			var mb := _model("story_bell", 1.3)
			if mb:
				n.add_child(mb)
			else:
				n.add_child(_make_prop("bell"))
		"bags":
			var m := Util.mat(Color(0.75, 0.65, 0.45), 0.9)
			for i in 6:
				n.add_child(Util.sphere(0.35, m, Vector3((i % 3 - 1) * 0.55, 0.25 + (i / 3) * 0.4, 0), Vector3(1.4, 0.6, 1.0)))
		"wood":
			var m := Util.mat(Color(0.5, 0.32, 0.18), 0.9)
			for i in 9:
				n.add_child(Util.cyl(0.15, 0.15, 2.0, m, Vector3((i % 3 - 1) * 0.32, 0.15 + (i / 3) * 0.3, 0), Vector3(PI / 2, 0, 0)))
		_:
			var m := Util.mat(Color(0.45, 0.3, 0.18), 0.9)
			n.add_child(Util.cyl(0.35, 0.4, 5.0, m, Vector3(0, 0.38, 0), Vector3(0, 0, PI / 2)))   # колода
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.85, 0.4)
	l.light_energy = 0.8
	l.omni_range = 3.0
	l.position = Vector3(0, 1.2, 0)
	n.add_child(l)
	return n


func _crane_pose(cr: Dictionary) -> void:
	(cr["turn"] as Node3D).rotation.y = cr["a_turn"]
	(cr["boom"] as Node3D).rotation.z = -cr["a_boom"]
	(cr["slide"] as Node3D).position = Vector3(-float(cr["ext"]), 0, 0)
	var tip: Vector3 = (cr["tip"] as Node3D).global_position
	var g := Util.bridge_y(tip)
	cr["len"] = clampf(float(cr["len"]), 0.6, maxf(0.7, tip.y - g - 0.3))
	var hp := tip - Vector3(0, float(cr["len"]), 0)
	(cr["hook"] as Node3D).global_position = hp
	var rope: MeshInstance3D = cr["rope"]
	rope.global_position = (tip + hp) / 2.0
	rope.scale = Vector3(1, float(cr["len"]), 1)
	if cr["held"]:
		(cr["held"] as Node3D).global_position = hp - Vector3(0, 0.9, 0)


func _run_crane(m: Dictionary, me: Vector3, dt: float) -> void:
	var id: String = m["id"]
	if not _cranes.has(id):
		return
	var cr: Dictionary = _cranes[id]
	var near := _flat(me, (cr["node"] as Node3D).global_position) < 7.0
	if ui:
		ui.crane_offer(near and _crane_on == "", id)


func crane_enter(id: String) -> void:
	## Сісти в кабіну автокрана: двері відчиняються, герой у кабіні, далі — їхати або керувати стрілою.
	if not _cranes.has(id) or ui == null:
		return
	_crane_on = id
	var cr: Dictionary = _cranes[id]
	cr["door_t"] = 1.0
	ui.crane_panel(true)
	if main:
		main._mount_state = "story"
		main._mount_kind = "crane"
		if main.girl:
			main.girl.visible = false
		if main.rig:
			main.rig.dist_max = maxf(main.rig.dist_max, 34.0)
			main.rig._want_dist = 18.0
	_audio("door_open", -6.0)


func _crane_exit() -> void:
	if _crane_on != "" and _cranes.has(_crane_on):
		var cr: Dictionary = _cranes[_crane_on]
		cr["spd"] = 0.0
		cr["door_t"] = 1.0
		if main and main.girl and cr["chassis"]:
			var out: Vector3 = (cr["chassis"] as Node3D).to_global(Vector3(-0.26, 0, 0.2))
			main.girl.visible = true
			if String(main.get("_mount_state")) == "story":
				main._mount_state = ""
				main._mount_kind = ""
			main._nika_put(_ground(out), (cr["node"] as Node3D).rotation.y - PI / 2.0)
			_audio("door_close", -6.0)
	_crane_on = ""
	if ui:
		ui.crane_panel(false)


func crane_leave() -> void:
	_crane_exit()


func _crane_anim(cr: Dictionary, dt: float) -> void:
	## Двері (відчиняються на мить, коли сідаєш чи виходиш) і колеса.
	cr["door_t"] = maxf(0.0, float(cr["door_t"]) - dt)
	var want := 1.0 if float(cr["door_t"]) > 0.0 else 0.0
	cr["door"] = move_toward(float(cr["door"]), want, dt * 3.0)
	var a := smoothstep(0.0, 1.0, float(cr["door"])) * 1.15
	var ds: Array = cr["doors"]
	if ds.size() == 2:
		if ds[0]:
			(ds[0] as Node3D).rotation.y = -a
		if ds[1]:
			(ds[1] as Node3D).rotation.y = a
	for w in cr["wheels"]:
		var wn := w as Node3D
		var front := String(wn.name).contains("_1")
		wn.basis = Basis(Vector3.UP, float(cr["steer"]) if front else 0.0) * Basis(Vector3(0, 0, 1), float(cr["roll"]))


func _crane_hits(was: Transform3D, now: Transform3D) -> bool:
	## Чи в'їхав кран у перешкоду: перевіряємо точки вздовж боків і кутів. Точка, що вже стояла в перешкоді
	## (кран на місці роботи впритул до тину чи хати), виїзду не заважає — лише не можна заїхати глибше новою.
	if main == null or main.girl == null:
		return false
	var c := Vector2(now.origin.x, now.origin.z)
	if _crane_at.distance_to(c) > 1.5:             # перешкоди довкола крана — перебираємо всі лише раз на півтора метра
		_crane_at = c
		_crane_near = main.girl._obs().filter(func(o): return float(o[2]) >= 0.4 and (o[0] as Vector2).distance_to(c) < 7.5 + float(o[1]))
	for lx in [-0.46, -0.23, 0.0, 0.23, 0.46]:
		for lz in [-0.1, 0.1]:
			var l := Vector3(lx, 0, lz) * CRANE_LEN / maxf(was.basis.get_scale().x, 0.001)
			if _crane_blocked(now * l, absf(lx) > 0.4) and not _crane_blocked(was * l, absf(lx) > 0.4):
				return true
	return false


func _crane_blocked(p: Vector3, people := true) -> bool:
	var rz: float = main.world.outer.RIVER_Z
	if absf(p.z - rz) < 5.5 and absf(p.x) > 2.6:
		return true                                # у річку — ні, лише мостом
	for o in _crane_near:
		if (o[0] as Vector2).distance_squared_to(Vector2(p.x, p.z)) < pow(float(o[1]) + 0.1, 2.0):
			return true
	var q := Vector3(p.x, 0, p.z)
	if people and Util.push_solids(q, 0.1, [main.girl]).distance_to(q) > 0.01:
		return true
	if _crane_q == null:
		_crane_q = PhysicsShapeQueryParameters3D.new()
		var s := SphereShape3D.new()
		s.radius = 0.35
		_crane_q.shape = s
		_crane_q.collision_mask = 1 << 17
	_crane_q.transform.origin = Vector3(p.x, p.y + 1.1, p.z)
	return not root3d.get_world_3d().direct_space_state.intersect_shape(_crane_q, 1).is_empty()


var _crane_near: Array = []
var _crane_at := Vector2.INF
var _crane_q: PhysicsShapeQueryParameters3D


func _crane_drive(cr: Dictionary, inp: Dictionary, dt: float) -> void:
	var j := Vector2.ZERO
	if main and main.hud and main.hud.get("flight") and main.hud.flight:
		j = main.hud.flight.joy
	var gas := j.y
	var st := -j.x
	if inp.get("fwd", false):
		gas = 1.0
	if inp.get("back", false):
		gas = -1.0
	if inp.get("sl", false):
		st = 1.0
	if inp.get("sr", false):
		st = -1.0
	var want := gas * (CRANE_SPEED if gas > 0.0 else CRANE_SPEED * 0.5)
	cr["spd"] = move_toward(float(cr["spd"]), want, dt * (4.0 if absf(want) > 0.01 else 6.0))
	cr["steer"] = move_toward(float(cr["steer"]), st * 0.5, dt * 1.6)
	var spd := float(cr["spd"])
	var h: Node3D = cr["node"]
	if absf(spd) > 0.01:
		var was := h.global_transform
		h.rotation.y += spd * tan(float(cr["steer"])) / CRANE_BASE * dt
		var f := -h.global_basis.x.normalized()
		var np := h.global_position + Vector3(f.x, 0, f.z) * spd * dt
		h.global_position = _ground(np)
		if _crane_hits(was, h.global_transform):
			h.global_transform = was               # стіна, хата, дерево, тин, люди чи річка — кран стає
			cr["spd"] = 0.0
			spd = 0.0
		cr["roll"] = wrapf(float(cr["roll"]) + spd * dt / CRANE_WHEEL_R, -PI, PI)
	# герой у кабіні, камера стежить за краном
	if main and main.girl and cr["chassis"]:
		var seat: Vector3 = (cr["chassis"] as Node3D).to_global(Vector3(-0.27, 0.0, 0.05))
		var g = main.girl
		g.global_position = seat
		g._pl_y = seat.y
		if g._pl_body:
			g._pl_body.global_position = Vector3(seat.x, 0, seat.z)
		if main.rig:
			var foc := h.global_position + Vector3(0, 3.0, 0)
			main.rig.focus = foc
			main.rig.target = foc
			if absf(spd) > 0.5:
				var f2 := -h.global_basis.x
				var wy := rad_to_deg(atan2(f2.x, f2.z)) + 180.0
				main.rig.yaw += wrapf(wy - main.rig.yaw, -180.0, 180.0) * (1.0 - exp(-dt * 1.2))
				main.rig.yaw_center = main.rig.yaw


func crane_tick(inp: Dictionary, dt: float) -> void:
	## Кожен кадр, поки відкрита панель крана: inp — які кнопки затиснуто.
	if _crane_on == "" or not _cranes.has(_crane_on):
		return
	var cr: Dictionary = _cranes[_crane_on]
	_crane_drive(cr, inp, dt)
	if inp.get("left", false):
		cr["a_turn"] = float(cr["a_turn"]) + dt * 0.6
	if inp.get("right", false):
		cr["a_turn"] = float(cr["a_turn"]) - dt * 0.6
	if inp.get("up", false):
		cr["a_boom"] = minf(1.3, float(cr["a_boom"]) + dt * 0.35)
	if inp.get("down", false):
		cr["a_boom"] = maxf(0.0, float(cr["a_boom"]) - dt * 0.35)
	if inp.get("out", false):
		cr["ext"] = minf(CRANE_SLIDE, float(cr["ext"]) + dt * 0.06)
	if inp.get("in", false):
		cr["ext"] = maxf(0.0, float(cr["ext"]) - dt * 0.06)
	if inp.get("lower", false):
		cr["len"] = float(cr["len"]) + dt * 2.5
	if inp.get("raise", false):
		cr["len"] = float(cr["len"]) - dt * 2.5
	_crane_pose(cr)


func crane_hook_info() -> String:
	if _crane_on == "" or not _cranes.has(_crane_on):
		return ""
	var cr: Dictionary = _cranes[_crane_on]
	var hp: Vector3 = (cr["hook"] as Node3D).global_position
	var m := _mission_by_id(_crane_on)
	var need := int(m.get("count", 1))
	if cr["held"]:
		var d := _flat(hp, cr["drop"])
		return "Вантаж на гаку · до кільця %d м · висота %d м · %d/%d" % [int(d), int(hp.y - Util.bridge_y(hp)), int(cr["got"]), need]
	var best := INF
	for c in cr["cargo"]:
		if not bool((c as Node3D).get_meta("placed", false)):
			best = minf(best, (c as Node3D).global_position.distance_to(hp))
	return "До вантажу %.1f м · %d/%d" % [best, int(cr["got"]), need]


func crane_grab() -> void:
	## Зачепити найближчий вантаж (гак ближче 2 м) або відпустити той, що на гаку.
	if _crane_on == "" or not _cranes.has(_crane_on):
		return
	var cr: Dictionary = _cranes[_crane_on]
	var m := _mission_by_id(_crane_on)
	var hp: Vector3 = (cr["hook"] as Node3D).global_position
	if cr["held"]:
		var c: Node3D = cr["held"]
		var drop_h := float(m.get("drop_h", 0.0))
		var ok := _flat(hp, cr["drop"]) < float(m.get("drop_r", 3.0))
		if ok and drop_h > 0.0:
			ok = hp.y - Util.bridge_y(hp) >= drop_h - 1.5
		cr["held"] = null
		_audio("metal_drop", -4.0, 0.7)
		if ok:
			c.set_meta("placed", true)
			if drop_h > 0.0:
				c.global_position = _ground(cr["drop"]) + Vector3(0, drop_h, 0)     # дзвін повис на дзвіниці
			else:
				c.global_position = _ground(hp)
			cr["got"] = int(cr["got"]) + 1
			if int(cr["got"]) >= int(m.get("count", 1)):
				_crane_exit()
				_busy = true
				complete(m)
			elif ui:
				ui.toast("Є! Ще %d" % (int(m.get("count", 1)) - int(cr["got"])), 2.0)
		else:
			c.global_position = _ground(hp)
			if ui:
				ui.toast("Не туди! Опусти вантаж у золоте кільце." if drop_h <= 0.0 else "Підніми вище й наведи на кільце!", 3.0)
		return
	for c in cr["cargo"]:
		var cn := c as Node3D
		if bool(cn.get_meta("placed", false)):
			continue
		if cn.global_position.distance_to(hp) < 2.4 or (_flat(cn.global_position, hp) < 1.5 and hp.y - cn.global_position.y < 3.0):
			cr["held"] = cn
			_audio("metal_drop", -6.0, 1.3)
			_crane_pose(cr)
			return
	if ui:
		ui.toast("Гак далеко від вантажу — опусти його ближче.", 2.5)


func _mission_by_id(mid: String) -> Dictionary:
	for lv in Data.LEVELS:
		for m in lv["missions"]:
			if m["id"] == mid:
				return m
	return {}
