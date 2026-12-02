extends "res://scripts/farmhand.gd"
## Медсестра Уляна — працює в медпункті на краю нового села (clinic.gd): сидить за столом і пише в журналі,
## розкладає ліки в шафі, застеляє кушетку, миє руки, дивиться у вікно. Живе в хаті рибалки Вакули
## (Хата_10, вільних хат у новому селі немає): зранку виходить із хати крізь двері й хвіртку, іде вулицею
## до медпункту, відчиняє двері й заходить; увечері — так само додому, де й лишається до ранку.
## Меню: поговорити, оглянути Ніку, дати вітамінку, розкласти ліки, застелити кушетку.

const HOME := "Хата_10"
const NAME := "Медсестра Уляна"
const FROM_H := 7.7
const TO_H := 18.6
# від хвіртки хати Вакули — внутрішньою вулицею до головного проходу, на північ до мосту
# і дорогою до крайніх хат — аж до стежки медпункту
const STREET := [Vector3(-18.0, 0, 145.0), Vector3(-15.6, 0, 142.8), Vector3(-11.4, 0, 140.0), Vector3(-7.2, 0, 137.6),
	Vector3(-3.0, 0, 135.0), Vector3(-0.6, 0, 131.5), Vector3(0.0, 0, 124.0), Vector3(-0.4, 0, 120.4), Vector3(-3.0, 0, 118.1),
	Vector3(-6.4, 0, 118.6), Vector3(-9.5, 0, 119.6), Vector3(-12.6, 0, 120.4)]
const LINES := ["Добрий день, Ніко! Я Уляна, тутешня медсестра.", "Мий руки перед їжею — і жодна хвороба не пристане!",
	"Якщо подряпалась — біжи до мене, зеленкою помажу.", "Узимку — шапку на вуха, влітку — панамку на голову!",
	"Ромашковий чай — найкращі ліки від застуди. Вєрка мені свіжу приносить.", "Здоров'я — то найбільше багатство."]
const TALK := [
	["Добрий день! А ви тут лікуєте?", "Лікую, Ніко! Подряпини, застуду, животик — з усім до мене. А якщо щось серйозне — викличемо лікаря з міста."],
	["А чому у вас білий халат?", "Бо на білому одразу видно, чи чистий. У медпункті все має бути чистеньке!"],
	["А вам не страшно бачити кров?", "Ні, сонечко. Я ж знаю, як допомогти — а коли знаєш, то й не страшно."],
	["Ви живете тут, у медпункті?", "Ні, ввечері йду додому — в хату до Вакули. Він мені щоразу рибки лишає на вечерю!"],
	["Як не захворіти?", "Мий руки, їж яблучка, гуляй надворі й лягай спати вчасно. Ото й увесь секрет!"],
]

var clinic                               # clinic.gd
var _talk_t := 0.0
var _greet_t := 0.0
var _was_inside := false
var _in_clinic := false                  # медсестра в кімнаті (або на ґанку)
var _sitting := false
var _talk_i := 0
var _fy := 0.0                           # висота підлоги під ногами (біля медпункту)


func start_nurse(cl, info: Dictionary) -> void:
	clinic = cl
	hut = info
	bounds = Rect2(-200.0, -75.0, 270.0, 250.0)
	_wide = bounds
	extra_obs = []
	arrive_h = FROM_H
	leave_h = TO_H
	walk_speed = 1.05
	run_speed = 2.0
	home_spot = info["inside"] if info.has("inside") else clinic.w(clinic.HUB)
	if on_time():
		on_duty = true
		_in_clinic = true
		position = clinic.w(clinic.HUB)
		position.y = clinic.FLOOR
		_fy = clinic.FLOOR
		_show(true)
	else:
		_show(false)
		if Game.hour() >= 12.0:
			_hut_light(true)
	_life()


func on_time() -> bool:
	var h := Game.hour()
	return h >= arrive_h and h < leave_h


# ------------------------------------------------------------------ кадр
func _process(delta: float) -> void:
	if clinic and visible:
		var gp := global_position
		if clinic.near(gp, 7.5):
			# крок «дійшов» ставить y = 0 — тож беремо й висоту з попереднього кадру (ґанок, сходи); у кімнаті — завжди на підлозі
			var cur: float = maxf(gp.y, _fy)
			if clinic.is_inside(gp):
				cur = maxf(cur, clinic.FLOOR - 0.05)
			_fy = main.world.outer.bazaar.floor_y(gp, cur) if main and main.world.outer.bazaar else cur
			global_position.y = _fy
		else:
			_fy = 0.0
			if not _near_hut and gp.y > 0.01 and absf(gp.z - 102.0) > 9.5:
				global_position.y = 0.0
		clinic.set_light(on_duty and _in_clinic and (Game.hour() >= 17.2 or Game.hour() < 7.9 or Game.is_night()))
	_acc_greet(delta)
	if _talk_t > 0.0:
		# розмовляє з героєм: стоїть лицем до нього
		_talk_t -= delta
		if _bubble_left > 0.0:
			_bubble_left -= delta
			if _bubble_left <= 0.0:
				bubble.visible = false
		var nk: Node3D = main.girl if main and main.girl else null
		if nk and not _sitting:
			var d := nk.global_position - global_position
			if Vector2(d.x, d.z).length() > 0.05:
				rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), 1.0 - exp(-delta * 5.0))
		if not _sitting:
			play("idle")
		if pose:
			pose.life = lerpf(pose.life, 1.0, 1.0 - exp(-delta * 3.0))
		return
	super(delta)


func _acc_greet(delta: float) -> void:
	## Ніка зайшла в медпункт — медсестра вітається (раз на візит).
	_greet_t -= delta
	if _greet_t > 0.0 or main == null or main.girl == null or clinic == null:
		return
	_greet_t = 0.5
	var ins: bool = main._ctl_girl and clinic.is_inside(main.girl.global_position)
	if ins and not _was_inside and visible and _in_clinic:
		say(["Добрий день, Ніко! Що в тебе болить?", "О, Ніко! Заходь, сідай, розказуй.", "Привіт, сонечко! Прийшла провідати?"][randi() % 3], 3.5)
		if not _sitting and doing == "" and not moving:
			face(main.girl.global_position)
	_was_inside = ins


# ------------------------------------------------------------------ дорога на роботу й додому
func _walk(p: Vector3, tol := 0.35) -> void:
	for i in 4:
		await go(p, false, false)
		if Vector2(global_position.x - p.x, global_position.z - p.z).length() < tol:
			return


func _arrive() -> void:
	var id := begin_job("arrive")
	await _out_of_hut()
	if id != job:
		return
	for wp in STREET:
		await _walk(wp, 0.8)
		if id != job:
			return
	await _enter_clinic()
	if id != job:
		return
	on_duty = true
	await on_arrived()
	end_job(id)


func _leave() -> void:
	var id := begin_job("leave")
	await before_leave()
	if id != job:
		return
	if _in_clinic:
		await _exit_clinic()
		if id != job:
			return
	on_duty = false                     # уже йде додому — справ не бере
	for i in range(STREET.size() - 1, -1, -1):
		await _walk(STREET[i], 0.8)
		if id != job:
			return
	await _walk(hut["street"], 0.5)
	await _into_hut()
	on_duty = false
	end_job(id)


func _enter_clinic() -> void:
	## Стежкою до ґанку, сходами нагору, відчиняє двері й заходить, зачиняє за собою.
	await _walk(clinic.w(clinic.PATH_END), 0.5)
	await _walk(clinic.w(clinic.STEPS), 0.35)
	await _walk(clinic.w(clinic.PORCH), 0.3)
	await _through(clinic.door, clinic.w(clinic.DOOR_AT), clinic.w(clinic.INSIDE))
	_in_clinic = true


func _exit_clinic() -> void:
	await _stand_up()
	await _walk(clinic.w(clinic.HUB), 0.4)
	await _walk(clinic.w(clinic.INSIDE), 0.3)
	_in_clinic = false
	await _through(clinic.door, clinic.w(clinic.DOOR_AT), clinic.w(clinic.PORCH))
	await _walk(clinic.w(clinic.STEPS), 0.35)
	await _walk(clinic.w(clinic.PATH_END), 0.5)


# ------------------------------------------------------------------ справи в медпункті
func on_arrived() -> void:
	say("Доброго ранку! Медпункт відчинено!", 3.0)


func before_leave() -> void:
	drop_basket()
	put_back_held()
	if _in_clinic:
		say("На сьогодні все. Бувайте здорові!", 3.0)


func work_step() -> void:
	if not _in_clinic:
		return
	var r := randf()
	if r < 0.4:
		await desk_job()
	elif r < 0.6:
		await meds_job(false)
	elif r < 0.72:
		await couch_job(false)
	elif r < 0.84:
		await wash_job()
	elif r < 0.92:
		await _look(clinic.WINDOW_SPOT, Vector3(0, 0, -1), ["Яка гарна погода!", "Річка сьогодні спокійна.", "Ось і сонечко визирнуло."])
	else:
		await _look(clinic.SHELF_SPOT, Vector3(-1, 0, 0), ["Так, зеленка є, йод є…", "Вата, бинти — усе на місці."])


func _room_go(p_local: Vector3, tol := 0.25) -> void:
	## Ходить кімнатою через середину (там вільно).
	await _stand_up()
	var cur: Vector3 = clinic.holder.to_local(global_position)
	if cur.distance_to(clinic.HUB) > 0.9 and p_local.distance_to(clinic.HUB) > 0.9 and Vector2(cur.x - p_local.x, cur.z - p_local.z).length() > 1.2:
		await _walk(clinic.w(clinic.HUB), 0.4)
	await _walk(clinic.w(p_local), tol)


func _face_dir(d: Vector3) -> void:
	face(global_position + clinic.wdir(d))
	await wait(0.4)


func desk_job() -> void:
	## Сідає за стіл і пише в журналі.
	var id := begin_job("desk")
	await _room_go(clinic.DESK_SIDE, 0.3)
	if id != job:
		return
	await _walk(clinic.w(clinic.SEAT), 0.12)
	if id != job:
		return
	rotation.y = atan2(clinic.wdir(Vector3(-1, 0, 0)).x, clinic.wdir(Vector3(-1, 0, 0)).z)
	_face_to = NAN
	_sitting = true
	play("idle")
	await sit_down(true, 1.6)
	if id != job:
		return
	if randf() < 0.5:
		say(["Запишу в журнал…", "Так, хто сьогодні приходив…", "Треба замовити ще бинтів."][randi() % 3], 2.5)
	var left := randf_range(25.0, 50.0)
	while left > 0.0 and id == job:
		await wait(1.0)
		left -= 1.0
	if id != job:
		return
	await _stand_up()
	end_job(id)


func _stand_up() -> void:
	if not _sitting:
		return
	_sitting = false
	if pose and float(pose.sit) > 0.0:
		await sit_down(false, 1.8)
	# крок назад від столу
	if clinic and clinic.holder:
		var l: Vector3 = clinic.holder.to_local(global_position)
		if l.distance_to(clinic.SEAT) < 0.4:
			await go(clinic.w(clinic.DESK_SIDE), false, false)


func meds_job(asked: bool) -> void:
	## Розкладає ліки в шафі: тягнеться до полиць, перебирає пляшечки.
	var id := begin_job("meds")
	if asked:
		say("Зараз розкладу ліки по поличках!", 2.5)
	await _room_go(clinic.CAB_SPOT, 0.2)
	if id != job:
		return
	await _face_dir(Vector3(-1, 0, 0))
	for k in (3 if asked else 2):
		busy = true
		play("tree_pick" if anims.get("tree_pick", "") != "" else "pick")
		await wait(clampf(anim_length("tree_pick") * 0.8, 2.0, 4.5))
		busy = false
		if id != job:
			return
		play("idle")
		await wait(0.6)
	if asked:
		Game.state["nurse_meds"] = int(Game.state.get("nurse_meds", 0)) + 1
		say("Готово! Усе на своїх місцях: йод, зеленка, вата, бинти.", 3.5)
	end_job(id)


func couch_job(asked: bool) -> void:
	## Застеляє кушетку чистим простирадлом.
	var id := begin_job("couch")
	if asked:
		say("Постелю чисте простирадло!", 2.5)
	await _room_go(clinic.COUCH_SPOT, 0.2)
	if id != job:
		return
	await _face_dir(Vector3(1, 0, 0))
	busy = true
	play("pick")
	await wait(clampf(anim_length("pick") * 0.9, 2.0, 4.0))
	busy = false
	if id != job:
		return
	play("idle")
	if asked:
		Game.state["nurse_beds"] = int(Game.state.get("nurse_beds", 0)) + 1
		say("От і чистенько! Можна лягати на огляд.", 3.0)
	end_job(id)


func wash_job() -> void:
	var id := begin_job("wash")
	await _room_go(clinic.WASH_SPOT, 0.2)
	if id != job:
		return
	await _face_dir(Vector3(1, 0, 0))
	busy = true
	play("drink" if anims.get("drink", "") != "" else "pick")
	say("Руки мити — то перше діло!", 2.5)
	await wait(2.5)
	busy = false
	if id != job:
		return
	play("idle")
	end_job(id)


func _look(spot: Vector3, dir: Vector3, words: Array) -> void:
	var id := begin_job("look")
	await _room_go(spot, 0.25)
	if id != job:
		return
	await _face_dir(dir)
	if randf() < 0.6:
		say(words[randi() % words.size()], 2.5)
	await wait(randf_range(3.0, 6.0))
	end_job(id)


# ------------------------------------------------------------------ розмова й меню
func talk_nika() -> void:
	## «Поговорити»: обертається лицем до героя й заводить розмову.
	var nk: Node3D = main.girl
	cancel_job()
	await _stand_up()
	_talk_t = 60.0
	if nk and main._mount_state == "":
		main._girl_face(global_position)
	var pair: Array = TALK[_talk_i % TALK.size()]
	_talk_i += 1
	if nk and main._ctl_girl:
		nk.say(String(pair[0]), 2.5)
	say(String(pair[1]), 4.0)
	main.audio.play_at("question", self, -4.0)
	var f := "res://assets/ui/nurse.png"
	main.hud.show_dialog(NAME, String(pair[1]) + "\n" + _news(), load(f) if ResourceLoader.exists(f) else null,
		func(): _talk_t = 0.0)


func _news() -> String:
	var c := int(Game.state.get("nurse_checks", 0))
	var v := int(Game.state.get("nurse_vitamins", 0))
	return "Оглядала тебе: %d раз. Вітамінок дала: %d.\nСкажи, що робити: оглянути тебе, дати вітамінку, розкласти ліки чи застелити кушетку." % [c, v]


func command(what: String) -> void:
	## З меню медсестри.
	if doing in ["arrive", "leave"] or not visible:
		say("Зачекай, я в дорозі!", 2.5)
		return
	_talk_t = 0.0
	match what:
		"check":
			await check_job()
		"vitamin":
			await vitamin_job()
		"meds":
			await meds_job(true)
		"couch":
			await couch_job(true)


func _to_nika(id: int) -> bool:
	## Підходить до Ніки (якщо вона поруч — у медпункті чи біля нього). false — Ніка далеко.
	var nk: Node3D = main.girl
	if nk == null or not nk.visible or global_position.distance_to(nk.global_position) > 14.0:
		say("Ніко, приходь до медпункту — там і поговоримо!", 3.0)
		return false
	if _in_clinic and not clinic.is_inside(nk.global_position):
		say("Заходь до мене в медпункт, Ніко, — там і огляну!", 3.0)        # крізь стіни не ходить
		return false
	await _stand_up()
	if id != job:
		return false
	var to := nk.global_position - global_position
	to.y = 0.0
	if to.length() > 1.1:
		var p := nk.global_position - to.normalized() * 0.85
		await _walk(p, 0.25)
		if id != job:
			return false
	face(nk.global_position)
	if main._mount_state == "" and main._ctl_girl:
		main._girl_face(global_position)
	await wait(0.4)
	return id == job


func check_job() -> void:
	## Оглядає Ніку: язичок, горлечко, градусник — і каже, що здорова.
	var id := begin_job("check")
	say("Зараз я тебе огляну!", 2.0)
	if not await _to_nika(id):
		end_job(id)
		return
	var nk = main.girl
	busy = true
	play("talk")
	say("Покажи язичок… Скажи «А-а-а»!", 3.0)
	await wait(2.6)
	if id != job:
		busy = false
		return
	if main._ctl_girl:
		nk.say("А-а-а-а!", 2.0)
		main._nika_gesture("talk", 2.0)
	await wait(2.2)
	say("Горлечко чисте. А тепер — градусник!", 3.0)
	await wait(3.0)
	if id != job:
		busy = false
		return
	play("idle")
	busy = false
	say("Тридцять шість і шість — здорова, як горішок!", 3.5)
	Game.state["nurse_checks"] = int(Game.state.get("nurse_checks", 0)) + 1
	await wait(1.2)
	if main._ctl_girl:
		nk.say("Ура! Дякую, тітко Уляно!", 2.5)
	end_job(id)


func vitamin_job() -> void:
	## Бере з шафи вітамінку й дає Ніці.
	var id := begin_job("vitamin")
	var nk = main.girl
	var far: bool = nk == null or global_position.distance_to(nk.global_position) > 14.0
	if far:
		say("Приходь до медпункту — дам тобі вітамінку!", 3.0)
		end_job(id)
		return
	say("Зараз дам тобі смачну вітамінку!", 2.5)
	if _in_clinic:
		await _room_go(clinic.CAB_SPOT, 0.2)
		if id != job:
			return
		await _face_dir(Vector3(-1, 0, 0))
		busy = true
		play("tree_pick" if anims.get("tree_pick", "") != "" else "pick")
		await wait(1.6)
		busy = false
		if id != job:
			return
	var it := Util.thing("vitamins")
	if it == null:
		end_job(id)
		return
	for c in it.get_children():
		if c is Area3D:
			(c as Area3D).input_ray_pickable = false
	hold(it, Vector3(0, 0.02, 0.04))
	play("idle")
	if not await _to_nika(id):
		put_back_held()
		end_job(id)
		return
	say("Тримай, Ніко! Аскорбінка — для міцного здоров'я.", 3.0)
	var o := drop()
	if o == null:
		end_job(id)
		return
	main.world.yard_root.add_child(o)
	o.global_position = global_position + Vector3(0, 1.0, 0) + (nk.global_position - global_position).normalized() * 0.3
	for c in o.get_children():
		if c is Area3D:
			(c as Area3D).input_ray_pickable = true
	if main._ctl_girl and nk.visible:
		var to: Vector3 = nk.global_position + Vector3(0, 0.5, 0) + nk.global_transform.basis.z.normalized() * 0.22
		var tw := create_tween()
		tw.tween_property(o, "global_position", to, 0.7).set_trans(Tween.TRANS_SINE)
		await tw.finished
		if is_instance_valid(o):
			await nk.take_item(o, "vitamins")
			nk.say("Дякую! Вітамінка — як цукерка!", 2.5)
	else:
		o.global_position = Obstacles.push_out(nk.global_position + Vector3(0.4, 0.05, 0.4), 0.25)
	Game.state["nurse_vitamins"] = int(Game.state.get("nurse_vitamins", 0)) + 1
	end_job(id)
