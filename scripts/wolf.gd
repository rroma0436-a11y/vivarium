extends Node3D
## Вовк (assets/models/wolf.glb: Meshy-модель + скелет і анімації idle, walk, run, sit, lie, howl).
## Живе за болотом, на північ від нього (лігво DEN_C): стоїть, ходить, сидить, лежить, виє.
## Дуже рідко (по одному) обходить болото й підходить до хати лісника, але не ближче ніж за кілька метрів від галявини,
## постоїть, посидить — і йде назад. Обминає дерева, інші перешкоди, воду болота й галявину з хатою.
## Вузол — дитина вузла хати лісника (позиція локальна), усі розрахунки перешкод — у координатах світу (x, z).

const SIZE := 0.75                    # висота, м
const FAR := 140.0                    # далі від камери — завмирає
const WALK := 0.7                     # м/с
const WALK_NAT := 0.5                 # м/с, з якою швидкістю анімація walk іде в темпі 1.0
const RUN := 2.4                      # м/с
const RUN_NAT := 2.0
const HERO_R := 1.1                   # ближче цього до Ніки вовк не підходить (вона для нього — рухома перешкода)
const AVOID := 3.2                    # ближче цього до Ніки — тікає
const LOOK := 1.4                     # на скільки метрів уперед дивиться, обминаючи перешкоди
const BODY := 0.55                    # півширина тіла для зіткнень з деревами
const CELL := 4.0
const SWAMP_C := Vector2(-24.0, -394.0)        # як у world_outer.gd
const DEN_C := Vector2(-26.0, -428.0)          # лігво: за болотом, на північ
const DEN_R := 9.0
const WORLD_LIMIT := 436.0                     # далі від початку координат не заходимо (межа світу 440)
const ARC_R := 34.0                            # радіус обходу болота
const VISIT_DIST := 15.5                       # відстань від центру хати до місця, де вовк постоїть
const AREA_C := Vector2(-24.0, -395.0)         # область, перешкоди з якої кешуємо
const AREA_R := 80.0

static var _grid := {}
static var _grid_n := -1
static var _hero := Vector2.INF                # де зараз Ніка (світ, x z)
static var _visitor = null                     # хто зараз у гостях біля хати (вовк за раз лише один)

var model: Node3D
var ap: AnimationPlayer
var anims := {}
var _st := "stand"                    # stand, walk, run, sit, lie, howl
var _mode := "den"                    # den — живе в лігві; out — іде до хати; stay — стоїть неподалік; back — повертається
var _route: Array = []                # точки шляху (Vector2 у світі)
var _arc: Array = []
var _out_n := 0
var _timer := 2.0
var _stay := 0.0
var _visit_cd := 0.0
var _stuck := 0.0
var _last := Vector2.ZERO
var _bias := 1.0
var _fixed := false


func setup(at: Vector3, yaw: float) -> void:
	model = Models.spawn(self, "wolf", SIZE)
	if model == null:
		return
	position = at
	rotation.y = yaw
	model.scale = Vector3.ONE * randf_range(0.94, 1.06)
	ap = Models.anim_player(model)
	anims = {
		"stand": Models.find_anim(ap, ["idle"]), "walk": Models.find_anim(ap, ["walk"]), "run": Models.find_anim(ap, ["run"]),
		"sit": Models.find_anim(ap, ["sit"]), "lie": Models.find_anim(ap, ["lie"]), "howl": Models.find_anim(ap, ["howl"]),
	}
	Models.set_loop(ap, [anims["stand"], anims["walk"], anims["run"], anims["sit"], anims["lie"]])
	if ap:
		ap.playback_default_blend_time = 0.35
	_timer = randf_range(0.5, 4.0)
	_visit_cd = randf_range(600.0, 1500.0)
	_play("stand")
	if ap:
		ap.seek(randf() * 3.0, true)          # три вовки не дихають синхронно


# ------------------------------------------------------------------ перешкоди
static func _ensure_grid() -> void:
	var src: Array = Obstacles.all if not Obstacles.all.is_empty() else Obstacles.outer
	if src.size() == _grid_n:
		return
	_grid_n = src.size()
	_grid.clear()
	for it in src:
		var c: Vector2 = it[0]
		if c.distance_to(AREA_C) > AREA_R:
			continue
		var k := Vector2i(floori(c.x / CELL), floori(c.y / CELL))
		if not _grid.has(k):
			_grid[k] = []
		_grid[k].append([c, float(it[1])])


static func _swamp_sd(p: Vector2) -> float:
	var d := p - SWAMP_C
	var a := atan2(d.y, d.x)
	var r := 18.0 * (1.0 + 0.22 * sin(3.0 * a + 1.0) + 0.13 * sin(5.0 * a + 2.0) + 0.09 * sin(2.0 * a + 0.5))
	return d.length() - r


static func _free(p: Vector2, water := 2.5, hero := true) -> bool:
	## Чи може вовк стояти в точці світу p: не на галявині з хатою, не у воді, не в дереві чи іншій перешкоді.
	if p.length() > WORLD_LIMIT or ForesterSite.near(p, 3.0) or _swamp_sd(p) < water:
		return false
	if hero and _hero != Vector2.INF and p.distance_to(_hero) < HERO_R:
		return false
	var cx := floori(p.x / CELL)
	var cz := floori(p.y / CELL)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var lst = _grid.get(Vector2i(cx + dx, cz + dz))
			if lst == null:
				continue
			for it in lst:
				if p.distance_to(it[0]) < float(it[1]) + BODY:
					return false
	return true


func _pos2() -> Vector2:
	return Vector2(position.x + ForesterSite.C.x, position.z + ForesterSite.C.z)


func _to_local(w: Vector2) -> Vector3:
	return Vector3(w.x - ForesterSite.C.x, 0.0, w.y - ForesterSite.C.z)


func _unblock() -> void:
	## Якщо вовк опинився в дереві чи воді — ставимо його на найближче вільне місце.
	var w := _pos2()
	if _free(w):
		return
	for ring in range(1, 14):
		for i in 12:
			var a := TAU * float(i) / 12.0 + float(ring)
			var q := w + Vector2(sin(a), cos(a)) * float(ring) * 0.6
			if _free(q):
				position = _to_local(q)
				return


func _den_point(from_me := Vector2.INF) -> Vector2:
	## Точка лігва: випадкова вільна; якщо задано Ніку — найвіддаленіша від неї з кількох.
	var best := _pos2()
	var best_d := -1.0
	for i in 16:
		var a := randf() * TAU
		var q := DEN_C + Vector2(cos(a), sin(a)) * sqrt(randf()) * DEN_R
		if not _free(q, 4.0):
			continue
		var d := q.distance_to(from_me) if from_me != Vector2.INF else randf()
		if d > best_d:
			best_d = d
			best = q
		if from_me == Vector2.INF:
			break
	return best


# ------------------------------------------------------------------ анімація й маршрути
func _play(k: String, sp := 1.0) -> void:
	if ap == null:
		return
	var n: String = anims.get(k, "")
	if n == "" or not ap.has_animation(n):
		return
	if ap.current_animation != n:
		ap.play(n, 0.35)
	ap.speed_scale = sp


func _enter(st: String, t: float) -> void:
	_st = st
	_timer = t
	_play(st)


func _walk_route(st: String, route: Array) -> void:
	_route = route
	_st = st
	_stuck = 0.0
	_last = _pos2()
	_play(st, (WALK / WALK_NAT) if st == "walk" else (RUN / RUN_NAT))


func _plan_visit() -> void:
	## Обхід болота дугою з боку s (схід чи захід) до місця неподалік від галявини лісника.
	var s := 1.0 if randf() < 0.5 else -1.0
	var arc: Array = []
	for deg in [-90.0, -60.0, -30.0, 0.0, 25.0, 50.0]:
		var a := deg_to_rad(deg)
		if s < 0.0:
			a = PI - a
		arc.append(SWAMP_C + Vector2(cos(a), sin(a)) * ARC_R)
	var c := Vector2(ForesterSite.C.x, ForesterSite.C.z)
	var spot := c + Vector2(s * VISIT_DIST, 0.0)
	for i in 12:
		var q := c + Vector2(s * VISIT_DIST, randf_range(-8.0, 8.0))
		if _free(q):
			spot = q
			break
	_arc = arc
	var route := arc.duplicate()
	route.append(spot)
	_out_n = route.size()
	_mode = "out"
	_visitor = self
	_walk_route("walk", route)


func _plan_back(st := "walk") -> void:
	## Назад у лігво: пройдені точки обходу у зворотному порядку.
	var reached := clampi(_out_n - _route.size(), 0, _arc.size()) if _mode == "out" else _arc.size()
	var route: Array = []
	for i in range(reached - 1, -1, -1):
		route.append(_arc[i])
	route.append(_den_point())
	_mode = "back"
	_walk_route(st, route)


func _arrived() -> void:
	match _mode:
		"out":
			if _pos2().distance_to(Vector2(ForesterSite.C.x, ForesterSite.C.z)) > 30.0:
				_plan_back()                       # не дійшов (застряг серед дерев) — повертається в лігво
				return
			_mode = "stay"
			_stay = randf_range(25.0, 50.0)
			_enter("stand", randf_range(2.0, 5.0))
		"back":
			_mode = "den"
			if _visitor == self:
				_visitor = null
			_visit_cd = randf_range(600.0, 1500.0)
			_enter("stand", randf_range(3.0, 8.0))
		_:
			_enter("stand", randf_range(3.0, 8.0))


func _flee(me: Vector2) -> void:
	if _mode == "den":
		_walk_route("run", [_den_point(me)])
	else:
		_plan_back("run")


func _next() -> void:
	## Що робити далі, коли час стану вийшов.
	if _mode == "stay" and _stay <= 0.0:
		_plan_back()
		return
	match _st:
		"stand":
			var r := randf()
			if r < 0.5 and _mode == "den":
				if _visitor == null and _visit_cd <= 0.0:
					_plan_visit()
				else:
					_walk_route("walk", [_den_point()])
			elif r < 0.75:
				_enter("sit", randf_range(4.0, 8.0))
			elif r < 0.9:
				_enter("lie", randf_range(8.0, 16.0))
			else:
				_enter("stand", randf_range(3.0, 6.0))
		"sit":
			if randf() < 0.45:
				_enter("howl", 4.4)
			else:
				_enter("stand", randf_range(2.0, 5.0))
		"howl":
			_enter("sit", randf_range(2.0, 4.0))
		"lie":
			_enter("stand", randf_range(2.0, 4.0))
		_:
			_enter("stand", randf_range(2.0, 6.0))


func _steer(w: Vector2, want: float) -> float:
	## Курс, яким можна йти, не наткнувшись на дерево, воду чи хату (INF — шляху немає).
	for off in [0.0, 0.45, 0.9, 1.4, 1.9, 2.5]:
		for sg in [_bias, -_bias]:
			var a: float = want + float(off) * float(sg)
			var dir := Vector2(sin(a), cos(a))
			if _free(w + dir * LOOK * 0.5) and _free(w + dir * LOOK):
				if off > 0.0:
					_bias = sg
				return a
			if off == 0.0:
				break
	return INF


func step(delta: float, cam: Vector3, me: Vector3) -> void:
	if model == null:
		return
	var far := global_position.distance_to(cam) > FAR
	model.visible = not far
	if ap:
		ap.active = not far
	if far:
		return
	if me != Vector3.INF:
		_hero = Vector2(me.x, me.z)
	_ensure_grid()
	if not _fixed and not _grid.is_empty():
		_fixed = true
		_unblock()
	_visit_cd -= delta
	if _mode == "stay":
		_stay -= delta
	var w := _pos2()
	# Ніка вплотную (сама наступила на вовка) — він відсувається від неї, а не стоїть у ній
	if _hero != Vector2.INF and w.distance_to(_hero) < HERO_R - 0.2:
		var away := (w - _hero).normalized() if w.distance_to(_hero) > 0.01 else Vector2(0, 1)
		var pushed := w + away * RUN * delta
		if _free(pushed, 2.5, false):
			position = _to_local(pushed)
			w = pushed
	# Ніка близько — тікає в лігво
	if me != Vector3.INF and _st != "run" and Vector2(me.x - w.x, me.z - w.y).length() < AVOID:
		_flee(Vector2(me.x, me.z))
	if _st == "walk" or _st == "run":
		if _route.is_empty():
			_arrived()
			return
		var tgt: Vector2 = _route[0]
		var to := tgt - w
		var reach := 3.0 if _route.size() > 1 else 1.0
		if to.length() < reach:
			_route.pop_front()
			_stuck = 0.0
			if _route.is_empty():
				_arrived()
			return
		# застряг (не рухається вже кілька секунд) — пропускаємо точку
		_stuck += delta
		if _stuck > 1.0:
			if w.distance_to(_last) < 0.4:
				if _stuck > 4.0:
					_unblock()
					_route.pop_front()
					_stuck = 0.0
					if _route.is_empty():
						_arrived()
					return
			else:
				_stuck = 0.0
				_last = w
		var h := _steer(w, atan2(to.x, to.y))
		if h == INF:
			return
		rotation.y = lerp_angle(rotation.y, h, 1.0 - exp(-delta * 6.0))
		if absf(angle_difference(rotation.y, h)) < 0.9:
			var sp := RUN if _st == "run" else WALK
			var nxt := w + Vector2(sin(rotation.y), cos(rotation.y)) * sp * delta
			if _free(nxt):
				position = _to_local(nxt)
		return
	_timer -= delta
	if _timer <= 0.0:
		_next()
