extends "res://scripts/farmhand.gd"
## Конюх Семен: живе в хаті села. Зранку приходить на ферму, відчиняє стайні й жене коней за задні ворота
## пастися (за 30 м від ферми); напуває їх на річці; одного запрягає у віз і їде до копиці по сіно.
## Увечері заганяє коней у стайні.

const STABLE_DOOR := Vector3(-187.0, 0, 39.7)          # перша стайня на фермі за ставком (двері на схід)
const STABLE_DOORS := [Vector3(-187.0, 0, 39.7), Vector3(-187.0, 0, 55.7), Vector3(-187.0, 0, 71.7)]
const HAY_WAY: Array = [Vector3(-152.0, 0, 47.0), Vector3(-152.0, 0, 32.0), Vector3(-171.5, 0, 32.0), Vector3(-171.5, 0, 20.0),
	Vector3(-160.0, 0, 10.0), Vector3(-120.0, 0, 9.5), Vector3(-45.0, 0, 9.5), Vector3(-25.5, 0, 9.0), Vector3(-24.5, 0, -30.0),
	Vector3(-24.5, 0, -50.0)]
const HAY_IN := Vector3(-21.9, 0, -57.0)              # звертає з дороги до копиці
const HAY_STOP := Vector3(-21.9, 0, -68.9)            # кінь став так, що віз — боком упритул до копиці (HAY_N)
const HAY_OUT := Vector3(-26.0, 0, -62.0)             # розвертається від копиці назад на дорогу
const MOUNT_X := 1.0                                   # де стає збоку воза, щоб вилізти на передок
const FENCE_N := 28.0                                  # північний (задній) бік забору ферми
const FENCE_S := 83.0                                  # південний (передній) бік — до річки
const N_IN := Vector3(-171.5, 0, 32.0)                 # задні ворота: зсередини ферми
const N_OUT := Vector3(-171.5, 0, 23.0)                # задні ворота: ззовні
const S_IN := Vector3(-171.5, 0, 78.0)                 # передні ворота: зсередини
const S_OUT := Vector3(-171.5, 0, 88.0)                # передні ворота: ззовні (до річки)
const OUT_PASTURE := Rect2(-184.0, -8.0, 25.0, 10.0)   # пасовисько за задніми воротами (≈30 м від ферми)
const DRINK_Z := 96.7                                  # де коні стають на березі річки
const RIVER_WAIT := Vector3(-164.5, 0, 92.5)           # де конюх чекає, поки коні п'ють
var _stand_h := 0.95                                   # висота стегон, коли стоїть

var riding: Node3D = null
var _trip_day := -1
var _talk_t := 0.0
var hay_load: Node3D                 # сіно на возі (росте, коли накладає)


func setup_groom(home: Vector3, route: Array) -> void:
	setup("groom", 1.78, {"idle": ["idle_13"], "walk": ["walking"], "run": ["running"], "talk": ["talk_with_hands"],
			"wave": ["big_wave"], "proud": ["proud_strut"], "pick": ["collect_object"], "drink": ["stand_and_drink"]},
		["idle", "walk", "run", "pick"],
		["Я — Семен, конюх. Мій гнідий — найкращий у селі!", "Коня треба чистити щодня й говорити з ним лагідно.",
		 "Зранку виганяю коней за задні ворота пастися, а вдень веду на річку напитися.", "Овес, вода й добре слово — ось уся наука.", "Тпру-у! Стій, красеню!"],
		[], "npc")
	Models.give_nika_anims(ap, anims)
	setup_pose()
	for h in horses():
		h.keeper_only = true
	start_farm(home, route, 6.8, 19.5)


func horses() -> Array:
	var list: Array = []
	if main.horse:
		list.append(main.horse)
	list.append_array(main.extra_horses)
	return list


func _process(delta: float) -> void:
	if _talk_t > 0.0 and riding == null:
		# розмовляє з Нікою: стоїть лицем до неї (справа, яку робив, чекає)
		_talk_t -= delta
		if _bubble_left > 0.0:
			_bubble_left -= delta
			if _bubble_left <= 0.0:
				bubble.visible = false
		var nk: Node3D = main.girl if main and main.girl else null
		if nk:
			var d := nk.global_position - global_position
			if Vector2(d.x, d.z).length() > 0.05:
				rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), 1.0 - exp(-delta * 5.0))
		play("talk")
		if pose:
			pose.life = lerpf(pose.life, 1.0, 1.0 - exp(-delta * 3.0))
		return
	if riding:
		if _bubble_left > 0.0:
			_bubble_left -= delta
			if _bubble_left <= 0.0:
				bubble.visible = false
		place_hips(riding.seat_global())
		rotation.y = riding.rotation.y
		# тримає віжки обома руками
		if pose:
			if riding.has_method("rein_global") and riding.rein_global(true) != Vector3.INF:
				pose.ik = {"LeftHand": [riding.rein_global(true), 1.0], "RightHand": [riding.rein_global(false), 1.0]}
			else:
				pose.ik = {}
		return
	super(delta)


func on_arrived() -> void:
	await horses_out()


const FENCE_W := -199.0                                # західний і східний боки забору ферми (x)
const FENCE_E := -128.0


func _in_fence(p: Vector3) -> bool:
	return p.x > FENCE_W and p.x < FENCE_E and p.z > FENCE_N and p.z < FENCE_S


func _goto(p: Vector3, tol := 1.3) -> void:
	var my := job
	await super(p, tol)
	if job != my or riding != null:
		return
	if global_position.distance_to(p) > tol + 1.0:
		await _unstick(p, tol, my)


func _unstick(p: Vector3, tol: float, my: int) -> void:
	## Застряг біля паркану: іде вздовж нього до найближчих воріт, проходить крізь них і пробує ще раз;
	## якщо й так не вийшло — просто стає на потрібне місце (щоб не стояти за парканом вічно).
	var inside_me := _in_fence(global_position)
	var inside_to := _in_fence(p)
	if inside_me != inside_to:
		var outer: Vector3 = global_position if not inside_me else p
		var north := outer.z < (FENCE_N + FENCE_S) / 2.0
		var gin: Vector3 = N_IN if north else S_IN
		var gout: Vector3 = N_OUT if north else S_OUT
		var seq: Array = [gout, gin] if not inside_me else [gin, gout]
		for v in seq:
			for i in 3:
				await go(v)
				if job != my:
					return
				if global_position.distance_to(v) < 1.5:
					break
	for i in 3:
		await go(p)
		if job != my:
			return
		if global_position.distance_to(p) <= tol + 1.0:
			return
	if global_position.distance_to(p) < 14.0:
		position = Vector3(p.x, position.y, p.z)


func _zone(p: Vector3) -> String:
	if p.z < FENCE_N:
		return "back"
	if p.z > FENCE_S:
		return "river"
	return "farm"


func _walk(p: Vector3) -> void:
	## Іде до точки, обходячи забір ферми крізь ворота.
	var a := _zone(global_position)
	var b := _zone(p)
	var via: Array = []
	if a == "farm" and b == "back":
		via = [N_IN, N_OUT]
	elif a == "back" and b == "farm":
		via = [N_OUT, N_IN]
	elif a == "farm" and b == "river":
		via = [S_IN, S_OUT]
	elif a == "river" and b == "farm":
		via = [S_OUT, S_IN]
	elif a == "back" and b == "river":
		via = [N_OUT, N_IN, S_IN, S_OUT]
	elif a == "river" and b == "back":
		via = [S_OUT, S_IN, N_IN, N_OUT]
	for v in via:
		await _goto(v, 1.5)
	await _goto(p, 1.5)


func _herdable() -> Array:
	## Коні, яких можна гнати (не запряжені, не під Нікою, не в стайні).
	var list: Array = []
	for h in horses():
		if h.mode in ["free", "to_pasture", "herded", "drinking", "to_shed"]:
			list.append(h)
	return list


func _pasture_spot(i: int, n: int) -> Vector3:
	var r := OUT_PASTURE
	var x := r.position.x + r.size.x * (i + 0.5) / maxf(1.0, n) + randf_range(-1.5, 1.5)
	return Vector3(x, 0, randf_range(r.position.y + 1.0, r.end.y - 1.0))


func _paddock_spot(h) -> Vector3:
	var r: Rect2 = h.home_pasture
	return Vector3(randf_range(r.position.x + 1.0, r.end.x - 1.0), 0, randf_range(r.position.y + 1.0, r.position.y + 12.0))


func _passed(herd: Array, m: int, i: int) -> bool:
	## Усі коні вже минули i-ту точку шляху (шлях із m точок)?
	for h in herd:
		if h.mode == "herded" and h._path.size() >= m - 1 - i:
			return false
	return true


func _behind(herd: Array, toward: Vector3) -> Vector3:
	## Місце позаду табуну (з протилежного боку від того, куди гнати).
	var c := Vector3.ZERO
	for h in herd:
		c += h.global_position
	c /= maxf(1.0, herd.size())
	c.y = 0.0
	var d := c - toward
	d.y = 0.0
	if d.length() < 0.5:
		d = Vector3(0, 0, 1)
	return c + d.normalized() * 5.0


func _drive(herd: Array, pts: Array, finals: Array, end_mode: String, stop_at: Vector3) -> void:
	## Жене табун точками pts (кожен кінь — трохи збоку, щоб не товклися), наприкінці кожен — у своє місце finals[i].
	## Сам іде слідом тими самими точками, не обганяючи останнього коня, і стає в stop_at.
	var my := job
	var n := herd.size()
	for i in n:
		var ofs := Vector3((i - (n - 1) / 2.0) * 1.3, 0, 0)
		var path: Array = []
		for p in pts:
			path.append(p + ofs)
		path.append(finals[i])
		herd[i].herd(path, end_mode)
		await wait(1.6)
		if job != my:
			return
	var m := pts.size() + 1
	for i in pts.size():
		var t := 0.0
		while t < 60.0 and not _passed(herd, m, i):
			t += 0.5
			await wait(0.5)
		if job != my:
			return
		await _goto(pts[i], 1.5)
	await _goto(stop_at, 1.5)


func _open_stables() -> void:
	## Обходить стайні, відчиняє їх і випускає коней надвір (стають біля стаєнь).
	var my := job
	var first := true
	var out: Array = []
	for d in STABLE_DOORS:
		var inside: Array = []
		for h in horses():
			if h.mode == "inside" and (h.door as Vector3).distance_to(d) < 2.0:
				inside.append(h)
		if inside.is_empty():
			continue
		await _walk(d + Vector3(1.6, 0, 0))
		if job != my:
			return
		await go(d + Vector3(-2.4, 0, 0), false, false)          # відчиняє двері й заходить у стайню
		face(d + Vector3(-5.0, 0, 0))
		say("Доброго ранку, коні! Виходьте!" if first else "Виходь, красеню, надвір!", 2.5)
		first = false
		await act("wave", 2.0)
		await go(d + Vector3(1.6, 0, 0), false, false)           # виходить надвір
		await go(d + Vector3(1.8, 0, 2.2), false, false)         # і стає збоку від дверей
		face(d)
		for h in inside:
			h.herd([d + Vector3(4.5, 0, randf_range(-2.5, 2.5))], "free")
			out.append(h)
			await wait(0.8)
	var t := 0.0
	while t < 15.0:
		var all_out := true
		for h in out:
			if h.mode == "herded":
				all_out = false
		if all_out:
			break
		t += 0.5
		await wait(0.5)


func _to_farm(herd: Array) -> void:
	## Тих коней, що за огорожею (на пасовиську чи біля річки), — заганяє на ферму.
	var my := job
	for z in ["back", "river"]:
		var grp: Array = []
		for h in herd:
			if _zone(h.global_position) == z:
				grp.append(h)
		if grp.is_empty():
			continue
		var pts: Array = [N_OUT, N_IN] if z == "back" else [S_OUT, S_IN]
		await _walk(_behind(grp, pts[0]) if z == "back" else RIVER_WAIT)
		if job != my:
			return
		say("Гайда на ферму, коні!", 2.0)
		var fin: Array = []
		for h in grp:
			h.pasture = h.home_pasture
			h.gate_way = []
			fin.append(_paddock_spot(h) if z == "back" else Vector3(randf_range(-176.0, -167.0), 0, randf_range(64.0, 70.0)))
		await _drive(grp, pts, fin, "free", (pts[1] as Vector3) + (Vector3(0, 0, 4.0) if z == "back" else Vector3(0, 0, -4.0)))
		if job != my:
			return


func horses_out() -> void:
	## Іде до стаєнь, відчиняє їх і випускає коней, а тоді жене табун за задні ворота — пастися за 30 м від ферми.
	var my := job
	await _open_stables()
	if job != my:
		return
	var herd: Array = []
	for h in _herdable():
		if _zone(h.global_position) != "back":
			herd.append(h)
	if herd.is_empty():
		say("Коні вже пасуться за фермою!", 2.5)
		return
	if herd.any(func(h): return _zone(h.global_position) == "river"):
		await _to_farm(herd)
		if job != my:
			return
	await _walk(_behind(herd, N_IN))
	if job != my:
		return
	say("Гей-гей, на пасовисько! Через задні ворота!", 2.5)
	await act("wave", 1.5)
	var fin: Array = []
	for i in herd.size():
		herd[i].pasture = OUT_PASTURE
		herd[i].gate_way = [N_IN, N_OUT]
		fin.append(_pasture_spot(i, herd.size()))
	await _drive(herd, [N_IN, N_OUT], fin, "free", Vector3(-171.5, 0, 6.0))
	if job == my:
		face(Vector3(OUT_PASTURE.get_center().x, 0, OUT_PASTURE.get_center().y))
		say("Пасіться, мої коні! Увечері прийду по вас.", 3.0)
		await act("wave", 1.5)


func horses_drink() -> void:
	## Жене коней до річки: з ферми — крізь передні ворота, з пасовиська за фермою — через усю ферму.
	## Коні стають на березі, нахиляють голови й п'ють; потім жене їх назад — на ферму або на пасовисько.
	var my := job
	if horses().any(func(h): return h.mode == "inside"):
		await _open_stables()
		if job != my:
			return
	var herd := _herdable()
	if herd.is_empty():
		say("Коні зараз зайняті — напою пізніше.", 2.5)
		return
	var back: Array = []
	var farm: Array = []
	for h in herd:
		if _zone(h.global_position) == "back":
			back.append(h)
		else:
			farm.append(h)
	var to_back := back.size() >= farm.size()
	var pts: Array
	if farm.is_empty():
		pts = [N_OUT, N_IN, S_IN, S_OUT]
	else:
		if not back.is_empty():
			await _to_farm(back)
			if job != my:
				return
		pts = [S_IN, S_OUT]
	await _walk(_behind(herd, pts[0]))
	if job != my:
		return
	say("Ходіть, коні, до річки — водички поп'ємо!", 2.5)
	await act("wave", 1.5)
	var n := herd.size()
	var fin: Array = []
	for i in n:
		var s := Vector3(-171.5 + (i - (n - 1) / 2.0) * 2.6, 0, DRINK_Z)
		fin.append(s)
		herd[i].drink_face = s + Vector3(0, 0, 3.0)
		herd[i].gate_way = [S_IN, S_OUT]
		herd[i].pasture = herd[i].home_pasture
	await _drive(herd, pts, fin, "drinking", RIVER_WAIT)
	if job != my:
		return
	var t := 0.0
	while t < 40.0 and herd.any(func(h): return h.mode == "herded"):
		t += 0.5
		await wait(0.5)
	face(Vector3(-171.5, 0, DRINK_Z))
	say("Пийте, мої хороші, пийте…", 3.0)
	await act("talk", 3.0)
	await wait(7.0)
	if job != my:
		return
	herd = herd.filter(func(h): return h.mode == "drinking")
	if herd.is_empty():
		return
	say("Напилися? Гайда назад — " + ("на пасовисько!" if to_back else "на ферму!"), 2.5)
	await act("wave", 1.5)
	fin = []
	for i in herd.size():
		if to_back:
			herd[i].pasture = OUT_PASTURE
			herd[i].gate_way = [N_IN, N_OUT]
			fin.append(_pasture_spot(i, herd.size()))
		else:
			herd[i].pasture = herd[i].home_pasture
			herd[i].gate_way = []
			fin.append(_paddock_spot(herd[i]))
	if to_back:
		await _drive(herd, [S_OUT, S_IN, N_IN, N_OUT], fin, "free", Vector3(-171.5, 0, 6.0))
	else:
		await _drive(herd, [S_OUT, S_IN], fin, "free", S_IN + Vector3(3.0, 0, -6.0))
	if job == my:
		say("Отак, напоєні!", 2.0)


func horses_in() -> void:
	## Заганяє всіх коней у стайні (запряженого — коли віз повернеться); з пасовиська — крізь задні ворота, від річки — крізь передні.
	var my := job
	var t := 0.0
	while main.horse and main.horse.mode == "hitched" and riding == null and t < 120.0:
		t += 1.0
		await wait(1.0)
	var herd := _herdable()
	var back := herd.filter(func(h): return _zone(h.global_position) == "back")
	var river := herd.filter(func(h): return _zone(h.global_position) == "river")
	if not back.is_empty():
		await _walk(_behind(back, N_OUT))
	elif not river.is_empty():
		await _walk(RIVER_WAIT)
	else:
		await _goto(STABLE_DOOR + Vector3(3.5, 0, 6.0), 1.5)
	if job != my:
		return
	say("Ходіть у стайні, мої коні!", 2.5)
	await act("wave", 2.0)
	for h in herd:
		h.kept_in = true
		h.send_home(true)
	var outside: Array = back + river
	t = 0.0
	while t < 40.0 and outside.any(func(h): return h.mode == "to_shed" and _zone(h.global_position) != "farm"):
		t += 1.0
		await wait(1.0)
	if job != my:
		return
	if not outside.is_empty():
		await _walk(STABLE_DOOR + Vector3(3.5, 0, 6.0))
	t = 0.0
	while t < 60.0:
		var all_in := true
		for h in horses():
			if h.mode in ["free", "to_pasture", "to_shed", "herded", "drinking"]:
				all_in = false
		if all_in:
			break
		t += 1.0
		await wait(1.0)


func can_go_hay() -> bool:
	var h = main.horse
	var c = main.horse_cart
	return c != null and h != null and not c.hitched and (h.mode == "free" or h.mode == "to_pasture" or h.mode == "inside") \
		and main._ctl_veh == null and main.grandpa.doing != "cart"


func work_step() -> void:
	var id := begin_job("stable")
	var h = main.horse
	var day := int(Game.state["day"])
	var hr := Game.hour()
	if can_go_hay() and _trip_day != day and hr > 8.5 and hr < 16.0:
		_trip_day = day
		await trip(id)
	else:
		var p := Vector3(randf_range(-181.0, -169.0), 0, randf_range(37.0, 70.0))
		await _goto(p, 1.5)
		if id == job:
			if randf() < 0.5:
				face(h.global_position if h else p)
				say(lines[randi() % lines.size()], 2.5)
				await act("talk", 3.0)
			else:
				await act("proud", minf(anim_length("proud"), 4.0))
	end_job(id)


func command(what: String) -> void:
	## Із меню конюха.
	if not on_duty:
		say("Зараз прийду на ферму!", 2.0)
		return
	if riding:
		say("Я на возі — от приїдемо, тоді!", 2.5)
		return
	match what:
		"out":
			cancel_job()
			var id := begin_job("stable")
			await horses_out()
			end_job(id)
		"in":
			cancel_job()
			var id := begin_job("stable")
			await horses_in()
			if id == job:
				say("Усі коні в стайнях!", 2.0)
			end_job(id)
		"water":
			cancel_job()
			var id := begin_job("stable")
			await horses_drink()
			end_job(id)
		"hay":
			if not can_go_hay():
				say("Віз зайнятий — поїду пізніше.", 2.5)
				return
			cancel_job()
			var id := begin_job("stable")
			_trip_day = int(Game.state["day"])
			await trip(id)
			end_job(id)


# ------------------------------------------------------------------ віз по сіно до копиці біля пшеничного поля
func _hay_bundle() -> MeshInstance3D:
	return Util.sphere(0.28, Util.mat(Color(0.86, 0.74, 0.38), 0.95), Vector3.ZERO, Vector3(1.4, 0.8, 1.1))


func _make_load(cart: Node3D) -> void:
	if hay_load and is_instance_valid(hay_load):
		return
	hay_load = Node3D.new()
	hay_load.position = Vector3(0, 0.75, -0.75)
	hay_load.add_child(Util.sphere(0.5, Util.mat(Color(0.86, 0.74, 0.38), 0.95), Vector3(0, 0.2, 0), Vector3(1.4, 0.7, 1.6)))
	cart.add_child(hay_load)
	hay_load.visible = false


func trip(id: int) -> void:
	var cart = main.horse_cart
	var horse = main.horse
	_make_load(cart)
	if horse.mode == "inside":
		horse.send_out()
	elif _zone(horse.global_position) != "farm":
		# кінь пасеться за огорожею — кличе його на ферму крізь ворота
		say("Гнідий, ходи-но сюди — поїдемо по сіно!", 2.5)
		var gw: Array = [N_OUT, N_IN] if _zone(horse.global_position) == "back" else [S_OUT, S_IN]
		horse.pasture = horse.home_pasture
		horse.gate_way = []
		horse.herd(gw + [cart.to_global(Vector3(3.0, 0, -3.0))], "free")
		var t := 0.0
		while t < 90.0 and horse.mode == "herded":
			t += 0.5
			await wait(0.5)
		if id != job:
			return
	say("Запряжу коня — поїду по сіно!", 3.0)
	await _goto(cart.to_global(Vector3(1.9, 0, 0.0)), 1.5)
	if id != job:
		return
	say("Но-о, мій коню, ходи сюди!", 2.0)
	await cart.bring_horse(horse)
	await _harness(cart)
	await _mount(cart)
	say("Но-о, рушаймо до копиці!", 2.0)
	cart.start_manual()
	for wp in HAY_WAY:
		await cart._horse_to(wp, 2.6, 2.0)
	await cart._horse_to(HAY_IN, 2.0, 1.0, false)
	await cart._horse_to(HAY_STOP, 1.4, 0.3, false)
	cart.speed = 0.0
	var hs: Vector3 = main.world.outer.HAY_N
	var side := -1.0 if cart.to_local(hs).x < 0.0 else 1.0
	await _dismount(cart, side)
	say("Наберу сінця з копиці.", 2.5)
	hay_load.visible = true
	for i in 3:
		hay_load.scale = Vector3.ONE * (0.4 + i * 0.3)
		var at: Vector3 = hs + (cart.global_position - hs).normalized() * 1.85
		at.y = 0.0
		await _goto(at, 0.5)
		face(hs)
		await act("pick", minf(anim_length("pick"), 2.5))
		var b := _hay_bundle()
		hold(b, Vector3(0, 0.2, 0.0))
		face(cart.global_position)
		await wait(0.5)
		await act("pick", minf(anim_length("pick"), 1.6))
		var l := drop()
		if l:
			l.queue_free()
		hay_load.scale = Vector3.ONE * (0.4 + (i + 1) * 0.2)
	hay_load.scale = Vector3.ONE
	say("Повний віз! Додому, коню!", 2.5)
	await _mount(cart, side)
	await cart._horse_to(HAY_OUT, 2.0, 1.5)
	for i in range(HAY_WAY.size() - 1, -1, -1):
		await cart._horse_to(HAY_WAY[i], 2.6, 2.0)
	await cart.drive_back()
	await _dismount(cart)
	# розвантажує сіно в копицю на фермі
	var fh: Node3D = main.farm_hay
	for i in 2:
		await _goto(cart.to_global(Vector3(1.4, 0, -0.6)), 1.2)
		face(cart.global_position)
		await act("pick", minf(anim_length("pick"), 2.0))
		hay_load.scale = Vector3.ONE * (0.6 - i * 0.3)
		hold(_hay_bundle(), Vector3(0, 0.2, 0.0))
		if fh:
			await _goto(fh.global_position + (cart.global_position - fh.global_position).normalized() * 1.8, 1.0)
			face(fh.global_position)
		var l2 := drop()
		if l2:
			l2.queue_free()
		if fh:
			main.add_farm_hay(0.25)
	hay_load.visible = false
	say("Сіно на фермі — Тарасик нагодує худобу.", 3.0)
	await _unharness(cart)
	cart.unhitch()
	say("Дякую, красеню! Відпочивай.", 2.5)


func _harness(cart: Node3D) -> void:
	## Бере упряж із воза й одягає коневі.
	await _goto(cart.to_global(Vector3(1.05, 0, -0.35)), 0.4)
	face(cart.to_global(Vector3(0, 0, -0.35)))
	await act("pick", minf(anim_length("pick"), 2.0))
	hold_upright(cart.take_harness(), 0.05, false, 0.3)
	say("Ось хомут — зараз одягнемо, красеню!", 2.0)
	await _goto(cart.to_global(Vector3(0.95, 0, 2.6)), 0.4)
	face(cart.to_global(Vector3(0, 0, 2.6)))
	await wait(0.4)
	await act("talk", 2.2)
	var l := drop()
	if l:
		l.queue_free()
	cart.harness_on()
	await wait(0.4)


func _unharness(cart: Node3D) -> void:
	## Знімає упряж із коня й кладе на віз.
	await _goto(cart.to_global(Vector3(0.95, 0, 2.6)), 0.4)
	face(cart.to_global(Vector3(0, 0, 2.6)))
	await wait(0.4)
	await act("talk", 2.0)
	hold_upright(cart.harness_off(), 0.05, false, 0.3)
	await _goto(cart.to_global(Vector3(1.05, 0, -0.35)), 0.4)
	face(cart.to_global(Vector3(0, 0, -0.35)))
	await act("pick", minf(anim_length("pick"), 2.0))
	var l := drop()
	if l:
		l.queue_free()
	cart.harness_to_cart()


func _climb(cart: Node3D, pts: Array, yaws: Array, sits: Array, durs: Array, moves: Array) -> void:
	## Перелазить (на віз чи з воза): стегна йдуть через точки pts (у системі воза), поворот і посадка — поступово.
	for i in durs.size():
		var d: float = durs[i]
		var t := 0.0
		play(String(moves[i]), 0.55)
		while t < d:
			t = minf(d, t + get_process_delta_time())
			var k := smoothstep(0.0, 1.0, t / d)
			var p: Vector3 = (pts[i] as Vector3).lerp(pts[i + 1], k)
			p.y += sin(k * PI) * 0.1
			if pose:
				pose.sit = lerpf(float(sits[i]), float(sits[i + 1]), k)
			rotation.y = cart.rotation.y + lerp_angle(float(yaws[i]), float(yaws[i + 1]), k)
			place_hips(cart.to_global(p))
			await get_tree().process_frame


func _mount(cart: Node3D, side := 1.0) -> void:
	## Підходить збоку до передка, стає ногою на маточину колеса, перелазить через борт і сідає.
	await _goto(cart.to_global(Vector3(side * MOUNT_X, 0, 0.4)), 0.35)
	stop()
	_face_to = NAN
	busy = true
	if pose:
		pose.sit = 0.0
	_stand_h = maxf(0.5, hips_world().y - global_position.y)
	var seat: Vector3 = cart.to_local(cart.seat_global())
	var inside := -side * PI / 2.0
	var pts := [cart.to_local(hips_world()), Vector3(side * 0.74, _stand_h + 0.36, 0.42),
		Vector3(side * 0.3, 0.6 + _stand_h * 0.9, 0.38), seat]
	var rel0 := wrapf(rotation.y - cart.rotation.y, -PI, PI)
	await _climb(cart, pts, [rel0, inside, inside * 0.5, 0.0], [0.0, 0.0, 0.15, 1.0], [0.6, 0.6, 0.7], ["walk", "walk", "idle"])
	if pose:
		pose.sit = 1.0
	busy = false
	riding = cart


func _dismount(cart: Node3D, side := 1.0) -> void:
	## Встає з передка, перелазить через борт, стає на маточину колеса й злазить на землю.
	riding = null
	if pose:
		pose.ik = {}
	stop()
	_face_to = NAN
	busy = true
	var seat: Vector3 = cart.to_local(cart.seat_global())
	var out := side * PI / 2.0
	var pts := [seat, Vector3(side * 0.3, 0.6 + _stand_h * 0.9, 0.38), Vector3(side * 0.74, _stand_h + 0.36, 0.42),
		Vector3(side * MOUNT_X, _stand_h, 0.4)]
	await _climb(cart, pts, [0.0, out, out, out], [1.0, 0.15, 0.0, 0.0], [0.7, 0.6, 0.6], ["idle", "walk", "walk"])
	var g: Vector3 = cart.to_global(Vector3(side * MOUNT_X, 0, 0.4))
	g.y = Util.hill_y(g) if Util.on_hill(g) else 0.0
	global_position = g
	if pose:
		pose.sit = 0.0
	model.position.y = _base_y
	busy = false
	play("idle")


func _obs() -> Array:
	## Крім звичайних перешкод — віз і кінь (щоб не проходив крізь них).
	var list: Array = Obstacles.items + extra_obs
	var c = main.horse_cart if main else null
	if c and is_instance_valid(c):
		for z in [-1.05, -0.35, 0.35, 1.05]:
			var p: Vector3 = c.to_global(Vector3(0, 0, z))
			list.append([Vector2(p.x, p.z), 0.62 if z < 1.0 else 0.45, 1.2])
	var h = main.horse if main else null
	if h and is_instance_valid(h) and h.visible:
		var f := Vector3(sin(h.rotation.y), 0, cos(h.rotation.y))
		for k in [-0.65, 0.0, 0.65]:
			var p2: Vector3 = h.global_position + f * k
			list.append([Vector2(p2.x, p2.z), 0.42, 1.5])
	return list


func talk_nika() -> void:
	## «Поговорити»: обертається лицем до Ніки й заводить розмову.
	var nk: Node3D = main.girl
	if riding == null:
		_talk_t = 60.0
	if nk and main._mount_state == "":
		main._girl_face(global_position)
	var txt: String = lines[_line % lines.size()] if lines.size() > 0 else ""
	_line += 1
	say(txt, 3.5)
	main.audio.play_at("question", self, -4.0)
	var f := "res://assets/ui/groom.png"
	main.hud.show_dialog("Конюх Семен", txt + "\n" + _horses_news(), load(f) if ResourceLoader.exists(f) else null,
		func(): _talk_t = 0.0)


func _horses_news() -> String:
	if riding:
		return "Я саме на возі — їду по сіно."
	var inside := 0
	var back := 0
	var river := 0
	var farm := 0
	for h in horses():
		if h.mode == "inside" or h.mode == "to_shed":
			inside += 1
		elif h.mode == "hitched" or h.mode == "parked":
			continue
		elif _zone(h.global_position) == "back":
			back += 1
		elif _zone(h.global_position) == "river":
			river += 1
		else:
			farm += 1
	var parts: Array = []
	if inside > 0:
		parts.append("у стайнях — %d" % inside)
	if farm > 0:
		parts.append("на леваді — %d" % farm)
	if back > 0:
		parts.append("на пасовиську за фермою — %d" % back)
	if river > 0:
		parts.append("біля річки — %d" % river)
	var t := ("Коні зараз: " + ", ".join(parts) + ".\n") if not parts.is_empty() else ""
	return t + "Скажи, що робити: випустити коней пастися, напоїти, загнати в стайні чи поїхати по сіно."


func before_leave() -> void:
	await horses_in()
	say("Добраніч, коні!", 2.0)


func debug_trip() -> void:
	position = STABLE_DOOR + Vector3(3.0, 0, 2.0)
	on_duty = true
	_show(true)
	var id := begin_job("stable")
	await trip(id)
	end_job(id)
