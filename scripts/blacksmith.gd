extends "res://scripts/farmhand.gd"
## Коваль Гнат — працює в кузні на фермі (південно-східний куток за пасовиськом): розпалює горно, б'є молотом по ковадлі
## (іскри, дзвін, світло з печі), у вільний час роздуває жар. Живе в новому селі за річкою (хата Сані, Хата_05)
## й щодня їздить на ферму велосипедом (farmhand.gd). Меню: поговорити, викувати підкову, нагострити інструмент,
## роздмухати горно. Кузня (модель forge.glb + ковадло anvil.glb + світло, дим, іскри) будується тут же — build_forge().

# --- кузня: фасад (піч, ковадло) дивиться на північ, до подвір'я ферми; тил — до південного забору (z = 83)
const FORGE_POS := Vector3(-139.5, 0, 80.3)
const FORGE_YAW := PI                    # якщо піч стоїть задом до ковадла — змінити на 0.0
const FORGE_H := 2.45                    # висота печі у грі, м
const ANVIL_H := 0.5                     # висота ковадла у грі: молот у «Heavy_Hammer_Swing» б'є низько (≈0,4 м від землі)
const ANVIL_POS := Vector3(-139.7, 0, 77.3)           # попереду-праворуч від коваля (удар припадає на точку ≈(−0,2; +0,45) від нього)
const SMITH_SPOT := Vector3(-139.5, 0, 76.85)         # де стоїть коваль біля ковадла (дивиться на південь)
const FIRE_AT := Vector3(-139.5, 1.15, 78.5)          # світло від жару — перед челюстями печі
const SMOKE_AT := Vector3(-139.7, 2.4, 80.6)          # димар
const HIT_T := 1.74                      # через скільки секунд після початку помаху (довжина 1,83 с) молот б'є по ковадлі: іскри, дзвін
const HAMMER_TILT := 0.45                # на скільки руків'я молота відхилене від осі «мізинець → великий палець» до напряму передпліччя
const WALK_IN := [Vector3(-158.0, 0, 78.5), Vector3(-149.0, 0, 77.8), SMITH_SPOT]   # від велосипеда біля воріт — до ковадла

var forge: Node3D
var anvil: Node3D
var _light: OmniLight3D
var _flames: CPUParticles3D
var _smoke: CPUParticles3D
var _sparks: CPUParticles3D
var _fire_k := 0.0                       # 0…1 — наскільки горить горно
var _flare := 0.0                        # секунди «роздуву» (яскравіше й вище полум'я)
var _clock := 0.0
var _talk_t := 0.0
var _hits := 0


# ------------------------------------------------------------------ кузня
func build_forge(parent: Node3D) -> void:
	forge = Models.spawn(parent, "forge", FORGE_H)
	if forge:
		forge.position = FORGE_POS
		forge.rotation.y = FORGE_YAW
	else:
		forge = Node3D.new()
		parent.add_child(forge)
		forge.position = FORGE_POS
		forge.add_child(Util.box(Vector3(2.8, 1.8, 1.6), Util.mat(Color(0.36, 0.34, 0.33), 0.95), Vector3(0, 0.9, 0)))
	forge.name = "Forge"
	anvil = Models.spawn(parent, "anvil", ANVIL_H)
	if anvil == null:
		anvil = Node3D.new()
		parent.add_child(anvil)
		anvil.add_child(Util.box(Vector3(0.5, 0.18, 0.2), Util.mat(Color(0.25, 0.25, 0.28), 0.5, 0.6), Vector3(0, 0.4, 0)))
		anvil.add_child(Util.cyl(0.18, 0.22, 0.3, Util.mat(Color(0.45, 0.32, 0.2), 0.9), Vector3(0, 0.15, 0)))
	anvil.name = "Anvil"
	anvil.position = ANVIL_POS
	# перешкоди: піч (три кола вздовж); ковадло — без перешкоди, щоб коваль міг стояти впритул
	for dx in [-1.1, 0.0, 1.1]:
		Obstacles.add_outer(FORGE_POS.x + dx, FORGE_POS.z - 0.15, 1.3, 2.4)
	# світло від жару
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.55, 0.22)
	_light.omni_range = 7.0
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	parent.add_child(_light)
	_light.position = FIRE_AT
	# полум'я над жаром
	var fl_mat := Util.mat(Color(1.0, 0.5, 0.12, 0.85), 1.0, 0.0, Color(1.0, 0.42, 0.08), 3.0)
	fl_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flames = _particles(parent, FIRE_AT + Vector3(0, -0.15, 0), 16, 0.8, fl_mat, 0.07, 0.15)
	_flames.direction = Vector3(0, 1, 0)
	_flames.spread = 22.0
	_flames.initial_velocity_min = 0.25
	_flames.initial_velocity_max = 0.6
	_flames.gravity = Vector3(0, 0.5, 0)
	_flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_flames.emission_sphere_radius = 0.18
	_flames.scale_amount_curve = _curve(1.0, 0.0)
	# дим із димаря
	var sm_mat := Util.mat(Color(0.35, 0.35, 0.36, 0.28), 1.0)
	sm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smoke = _particles(parent, SMOKE_AT, 10, 4.0, sm_mat, 0.25, 0.5)
	_smoke.direction = Vector3(0.25, 1, 0)
	_smoke.spread = 12.0
	_smoke.initial_velocity_min = 0.45
	_smoke.initial_velocity_max = 0.8
	_smoke.gravity = Vector3(0.1, 0.2, 0)
	_smoke.scale_amount_curve = _curve(0.4, 1.0)
	# іскри від удару по ковадлі (одним сплеском)
	var sp_mat := Util.mat(Color(1.0, 0.8, 0.3), 1.0, 0.0, Color(1.0, 0.7, 0.2), 4.0)
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sparks = _particles(parent, ANVIL_POS + Vector3(0, ANVIL_H + 0.03, 0), 18, 0.55, sp_mat, 0.018, 0.035)
	_sparks.one_shot = true
	_sparks.explosiveness = 1.0
	_sparks.direction = Vector3(0, 1, 0)
	_sparks.spread = 70.0
	_sparks.initial_velocity_min = 1.2
	_sparks.initial_velocity_max = 2.8
	_sparks.gravity = Vector3(0, -9.0, 0)
	_sparks.emitting = false
	_flames.emitting = false
	_smoke.emitting = false


func _particles(parent: Node3D, at: Vector3, amount: int, life: float, m: Material, smin: float, smax: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.scale_amount_min = smin
	p.scale_amount_max = smax
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 6
	sm.rings = 3
	sm.material = m
	p.mesh = sm
	parent.add_child(p)
	p.position = at
	return p


func _curve(a: float, b: float) -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, a))
	c.add_point(Vector2(1.0, b))
	return c


func _fire_wanted() -> bool:
	var h := Game.hour()
	return h >= arrive_h - 0.2 and h < leave_h + 0.15


func _fire_step(delta: float) -> void:
	if _light == null:
		return
	var want := 1.0 if _fire_wanted() else 0.0
	_fire_k = move_toward(_fire_k, want, delta * 0.4)
	_flare = maxf(0.0, _flare - delta)
	if _fire_k <= 0.001 and want == 0.0:
		if _light.light_energy != 0.0:
			_light.light_energy = 0.0
			_flames.emitting = false
			_smoke.emitting = false
		return
	_clock += delta
	var big := clampf(_flare / 2.0, 0.0, 1.0)
	var flick := 1.0 + 0.18 * sin(_clock * 13.0) + 0.1 * sin(_clock * 31.0 + 1.3)
	_light.light_energy = (0.9 + 1.4 * big) * _fire_k * flick
	_flames.scale_amount_max = 0.15 + 0.1 * big
	_flames.initial_velocity_max = 0.6 + 0.5 * big
	_flames.emitting = _fire_k > 0.05
	_smoke.emitting = _fire_k > 0.15


func _hit() -> void:
	## Удар молота по ковадлі: іскри й дзвін.
	_hits += 1
	if _sparks:
		_sparks.restart()
		_sparks.emitting = true
	if main and main.audio and anvil:
		main.audio.play_at("metal_drop", anvil, -5.0, randf_range(1.25, 1.55))


# ------------------------------------------------------------------ кадр
func _process(delta: float) -> void:
	_fire_step(delta)
	if _on_bike:
		super(delta)
		return
	if not visible:
		return                               # удома до ранку
	if _talk_t > 0.0:
		# розмовляє з героєм: стоїть лицем до нього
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
		play("idle")
		if pose:
			pose.life = lerpf(pose.life, 1.0, 1.0 - exp(-delta * 3.0))
		return
	super(delta)


# ------------------------------------------------------------------ розмова й меню
func talk_nika() -> void:
	## «Поговорити»: обертається лицем до героя й заводить розмову.
	var nk: Node3D = main.girl
	stop()
	_talk_t = 60.0
	if nk and main._mount_state == "":
		main._girl_face(global_position)
	var txt: String = lines[_line % lines.size()] if lines.size() > 0 else ""
	_line += 1
	say(txt, 3.5)
	main.audio.play_at("question", self, -4.0)
	var f := "res://assets/ui/blacksmith.png"
	main.hud.show_dialog("Коваль Гнат", txt + "\n" + _news(), load(f) if ResourceLoader.exists(f) else null,
		func(): _talk_t = 0.0)


func _news() -> String:
	var s := int(Game.state.get("smith_shoes", 0))
	var k := int(Game.state.get("smith_sharp", 0))
	var t := "Викував підків: %d. Нагострив інструментів: %d.\n" % [s, k]
	return t + "Скажи, що робити: викувати підкову, нагострити інструмент чи роздмухати горно."


func command(what: String) -> void:
	## Із меню коваля.
	if doing != "" or _on_bike:
		say("Зачекай, я зайнятий!", 2.5)
		return
	_talk_t = 0.0
	match what:
		"shoe":
			await forge_job("shoe")
		"sharpen":
			await forge_job("sharpen")
		"bellows":
			await bellows_job()


# ------------------------------------------------------------------ справи
func on_arrived() -> void:
	say("Доброго ранку! Піч уже розпалена!", 3.0)
	_flare = 4.0


func before_leave() -> void:
	## Перед відходом — кинути молот, якщо ще в руці.
	drop_basket()


func work_step() -> void:
	## Вільний час: частіше — кує, іноді роздуває жар чи прогулюється біля кузні.
	var r := randf()
	if r < 0.6:
		await forge_job("free")
	elif r < 0.8:
		await bellows_job()
	else:
		var p: Vector3 = places[randi() % places.size()] if not places.is_empty() else SMITH_SPOT
		await _goto(p + Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.4, 0.4)), 1.0)


func _to_anvil() -> void:
	await _goto(SMITH_SPOT, 0.5)
	face(SMITH_SPOT + Vector3(0, 0, 1))          # дивиться на південь: удар молота припадає на ковадло попереду-праворуч
	await wait(0.35)


func forge_job(kind: String) -> void:
	var id := begin_job(kind)
	if kind == "shoe":
		say("Викую підкову — на щастя!", 2.5)
	elif kind == "sharpen":
		say("Давай сюди — нагострю й відіб'ю лезо!", 2.5)
	await _to_anvil()
	if id != job:
		return
	_flare = maxf(_flare, 3.0)
	await _hammer(id, randf_range(9.0, 13.0) if kind != "free" else randf_range(7.0, 11.0))
	if id != job:
		return
	if kind == "shoe":
		Game.state["smith_shoes"] = int(Game.state.get("smith_shoes", 0)) + 1
		say("Готово! Ще одна підкова на щастя.", 3.0)
	elif kind == "sharpen":
		Game.state["smith_sharp"] = int(Game.state.get("smith_sharp", 0)) + 1
		say("Готово! Тепер ріже — аж іскрить!", 3.0)
	end_job(id)


func bellows_job() -> void:
	var id := begin_job("bellows")
	say("Роздую жар — нехай палає!", 2.5)
	await _goto(SMITH_SPOT + Vector3(0.7, 0, 0.9), 0.5)          # збоку від ковадла, лицем до жерла печі
	if id != job:
		return
	face(FORGE_POS)
	await wait(0.3)
	busy = true
	play("pick")
	_flare = 7.0
	await wait(clampf(anim_length("pick") * 0.9, 2.0, 4.0))
	busy = false
	if id != job:
		return
	play("idle")
	say("Ото гаряче буде залізо!", 2.5)
	await wait(1.0)
	end_job(id)


func _hammer(id: int, secs: float) -> void:
	## Б'є молотом по ковадлі secs секунд: анімація «важкий помах» (з лісника), іскри й дзвін у момент удару.
	_grab_hammer()
	busy = true
	var has_anim: bool = String(anims.get("hammer", "")) != ""
	if has_anim:
		play("hammer")
	var swing := anim_length("hammer") if has_anim else 1.6
	var t := 0.0
	var next := HIT_T
	while t < secs and id == job:
		await get_tree().process_frame
		t += get_process_delta_time()
		if t >= next:
			_hit()
			next += swing
	busy = false
	if id == job:
		play("idle")
	drop_basket()


func _grab_hammer() -> void:
	## Молот у правій руці: руків'я — вздовж «мізинець → великий палець», трохи нахилене до передпліччя; голова — на боці великого пальця.
	var h := Util.thing("hammer")
	h.scale = Vector3.ONE * 1.4
	var off := Vector3(0, 0.02, 0)
	var rot := Basis()
	var sks := model.find_children("*", "Skeleton3D", true, false)
	if not sks.is_empty() and pose:
		var sk: Skeleton3D = sks[0]
		var hb: int = pose.find(sk, "RightHand")
		var th: int = pose.find(sk, "RightHandThumb1")
		var pk: int = pose.find(sk, "RightHandPinky1")
		var md: int = pose.find(sk, "RightHandMiddle1")
		if hb >= 0 and th >= 0 and pk >= 0 and md >= 0:
			var gh := sk.get_bone_global_rest(hb)
			var inv := gh.basis.orthonormalized().inverse()
			var g: Vector3 = (inv * (sk.get_bone_global_rest(th).origin - sk.get_bone_global_rest(pk).origin)).normalized()
			var fd: Vector3 = (inv * (sk.get_bone_global_rest(md).origin - gh.origin)).normalized()
			var up: Vector3 = (g + fd * HAMMER_TILT).normalized()          # напрям руків'я (від низу до голови)
			var z: Vector3 = (fd - up * fd.dot(up)).normalized()            # довга вісь голови — уздовж передпліччя
			var x: Vector3 = up.cross(z).normalized()
			rot = Basis(x, up, z)
			off = fd * 0.04 - up * 0.12
	hold(h, off, false, rot)
