extends Node3D
## Грибний ліс далеко на півночі (дорога веде до нього від дому): гриби (білі, лисички, мухомори — їх не беремо!)
## і кущики ягід (суниці, малина, чорниці). Зібране щоранку виростає знову. Все — з коду, легке для телефона.
## Увесь дальній ліс за пшеничним полем — грибний: підберезники, опеньки, сироїжки, ожина, брусниці, трави.
## Центр лісу має збігатися з FOREST_C у world_outer.gd.

const CENTER := Vector3(-30.0, 0, -388.0)
const R := 80.0                                       # темний ліс на півночі — удвічі більший
const SWAMP_C := Vector3(-24.0, 0, -394.0)           # болото посеред лісу (SWAMP_C у world_outer.gd)
const FAR := Rect2(-200.0, -468.0, 400.0, 146.0)     # увесь дальній ліс за пшеничним полем: x, z, ширина, глибина
const FAR_LIMIT := 432.0                              # не далі межі, куди можна зайти

const EAST_C := Vector3(122.0, 0, -18.0)            # галявина грибного лісу на сході (EAST_FOREST_C у world_outer.gd)

var goods: Array = []          # {node, kind, pos, taken}
var _last_day := -1

const KINDS := {
	"borovyk": ["Білий гриб", true], "lysychky": ["Лисички", true], "mukhomor": ["Мухомор — отруйний, не чіпаємо!", false],
	"sunytsi": ["Суниці", true], "malyna": ["Малина", true], "chornytsi": ["Чорниці", true],
	"pidberezovyk": ["Підберезник", true], "openky": ["Опеньки", true], "syroizhky": ["Сироїжки", true],
	"ozhyna": ["Ожина", true], "brusnytsi": ["Брусниці", true], "vovchi": ["Вовчі ягоди — отруйні, не чіпаємо!", false],
	"romashka": ["Ромашка", true], "zvirobii": ["Звіробій", true], "chebrets": ["Чебрець", true], "myata": ["М'ята", true],
	"pidosykovyk": ["Підосичник", true], "maslyuk": ["Маслюки", true], "ryzhyk": ["Рижики", true],
	"poganka": ["Бліда поганка — отруйна, не чіпаємо!", false], "malynnyk": ["Малина", true],
	"deryvii": ["Деревій", true], "dzvinochky": ["Дзвіночки", true], "paporot": ["Папороть — хай росте", false],
	# темний північний ліс: цілющі трави, болотні ягоди й гриби
	"materynka": ["Материнка", true], "valeriana": ["Валеріана", true], "polyn": ["Полин", true], "podorozhnyk": ["Подорожник", true],
	"kropyva": ["Кропива", true], "pustyrnyk": ["Пустирник", true], "tsmyn": ["Цмин (безсмертник)", true], "lopukh": ["Лопух", true],
	"chystotil": ["Чистотіл", true], "kaliuzhnytsia": ["Калюжниця", true], "vakhta": ["Вахта трилистна", true],
	"zolototysiachnyk": ["Золототисячник", true], "zhyvokist": ["Живокіст", true],
	"shypshyna": ["Шипшина", true], "kalyna": ["Калина", true], "zhuravlyna": ["Журавлина", true], "moroshka": ["Морошка", true],
	"kozlyak": ["Козляк", true], "volnushka": ["Хвилинка (волнушка)", true], "hruzd": ["Груздь", true], "pechytsia": ["Печериці", true],
	"dozhdovyk": ["Дощовик", true], "smorchok": ["Зморшок", true],
}
const EXTRA_COL := {
	"materynka": Color(0.8, 0.45, 0.7), "valeriana": Color(0.95, 0.8, 0.85), "polyn": Color(0.65, 0.72, 0.5), "podorozhnyk": Color(0.4, 0.55, 0.25),
	"kropyva": Color(0.2, 0.45, 0.16), "pustyrnyk": Color(0.8, 0.5, 0.7), "tsmyn": Color(0.98, 0.88, 0.3), "lopukh": Color(0.28, 0.45, 0.2),
	"chystotil": Color(0.98, 0.85, 0.1), "kaliuzhnytsia": Color(0.98, 0.85, 0.15), "vakhta": Color(0.97, 0.9, 0.92),
	"zolototysiachnyk": Color(0.9, 0.45, 0.6), "zhyvokist": Color(0.5, 0.35, 0.75),
	"shypshyna": Color(0.9, 0.15, 0.1), "kalyna": Color(0.8, 0.05, 0.1), "zhuravlyna": Color(0.78, 0.06, 0.12), "moroshka": Color(0.95, 0.62, 0.12),
	"kozlyak": Color(0.55, 0.38, 0.12), "volnushka": Color(0.9, 0.62, 0.6), "hruzd": Color(0.93, 0.92, 0.82), "pechytsia": Color(0.95, 0.93, 0.88),
	"dozhdovyk": Color(0.93, 0.9, 0.82), "smorchok": Color(0.4, 0.3, 0.15),
}

static func swamp_sd(p: Vector3) -> float:
	## Усі виклики відкидають місця з малим значенням, тому на галявині лісника (ForesterSite) повертаємо «дуже глибоко»:
	## гриби, трави й пеньки там не ростуть.
	if ForesterSite.near(Vector2(p.x, p.z), 0.5):
		return -1000.0
	var d := Vector2(p.x - SWAMP_C.x, p.z - SWAMP_C.z)
	var a := atan2(d.y, d.x)
	return d.length() - 18.0 * (1.0 + 0.22 * sin(3.0 * a + 1.0) + 0.13 * sin(5.0 * a + 2.0) + 0.09 * sin(2.0 * a + 0.5))


var _mats := {}
var _balls := {}


func build(tree_spots: Array) -> void:
	## tree_spots — де стоять дерева (щоб гриби не росли просто в стовбурі).
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var plan := ["borovyk", "borovyk", "borovyk", "borovyk", "lysychky", "lysychky", "lysychky", "lysychky", "mukhomor", "mukhomor", "mukhomor",
		"sunytsi", "sunytsi", "malyna", "malyna", "chornytsi", "chornytsi", "chornytsi", "borovyk", "lysychky"]
	for kind in plan + plan + plan:
		var p := Vector3.ZERO
		for tries in 30:
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * R
			p = CENTER + Vector3(cos(a) * d, 0, sin(a) * d)
			var ok := swamp_sd(p) > 2.5
			for t in tree_spots:
				if Vector2(p.x - t[0], p.z - t[1]).length() < 1.3:
					ok = false
					break
			for g in goods:
				if (g["pos"] as Vector3).distance_to(p) < 2.0:
					ok = false
			if ok:
				break
		var n := Node3D.new()
		n.position = p
		n.rotation.y = rng.randf() * TAU
		add_child(n)
		_make(n, kind, rng)
		var pa := Util.pick_area("forest_item", Vector3(1.0, 0.8, 1.0), Vector3(0, 0.35, 0))
		pa.set_meta("item", goods.size())
		n.add_child(pa)
		goods.append({"node": n, "kind": kind, "pos": p, "taken": false})
	_far_goods(tree_spots)
	_east_goods(tree_spots)
	_north_goods(tree_spots)
	_north_decor(tree_spots)
	# м'який мох і опале листя під деревами — плями на землі
	var moss := Util.mat(Color(0.25, 0.4, 0.18), 1.0)
	var leaves := Util.mat(Color(0.5, 0.38, 0.2), 1.0)
	for i in 120:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * R
		var q := CENTER + Vector3(cos(a) * d, 0.03, sin(a) * d)
		if swamp_sd(q) < 1.0:
			continue
		var cy := Util.cyl(rng.randf_range(0.8, 1.8), rng.randf_range(0.8, 1.8), 0.02, moss if i % 3 else leaves, q)
		cy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cy)
	# пеньки й повалене дерево
	var bark := Util.mat(Color(0.4, 0.28, 0.18), 0.95)
	var cut := Util.mat(Color(0.8, 0.66, 0.45), 0.9)
	for i in 12:
		var a := rng.randf() * TAU
		var q := CENTER + Vector3(cos(a), 0, sin(a)) * rng.randf_range(3.0, R - 2.0)
		if swamp_sd(q) < 3.0:
			continue
		add_child(Util.cyl(0.28, 0.34, 0.45, bark, q + Vector3(0, 0.22, 0)))
		add_child(Util.cyl(0.28, 0.28, 0.02, cut, q + Vector3(0, 0.46, 0)))
		Obstacles.add_outer(q.x, q.z, 0.4, 0.5)
	var log := Util.cyl(0.25, 0.28, 4.5, bark, CENTER + Vector3(4.0, 0.25, 3.0))
	log.rotation = Vector3(0, 0.6, PI / 2.0)
	add_child(log)
	Obstacles.add_outer(CENTER.x + 4.0, CENTER.z + 3.0, 1.6, 0.6)
	for i in 110:
		var q := Vector3(rng.randf_range(FAR.position.x, FAR.end.x), 0.03, rng.randf_range(FAR.position.y, FAR.end.y))
		if Vector2(q.x, q.z).length() > FAR_LIMIT:
			continue
		var cy := Util.cyl(rng.randf_range(0.8, 1.8), rng.randf_range(0.8, 1.8), 0.02, moss if i % 3 else leaves, q)
		cy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cy)
	Obstacles.finish()


func _far_goods(tree_spots: Array) -> void:
	## Гриби, ягоди й трави по всьому дальньому лісу (свій rng — ближній грибний ліс лишається як був).
	var rng := RandomNumberGenerator.new()
	rng.seed = 78
	var cell := 2.0
	var grid := {}
	for t in tree_spots:
		if t[1] < FAR.position.y - 5.0 or t[1] > FAR.end.y + 5.0:
			continue
		var k := Vector2i(floori(t[0] / cell), floori(t[1] / cell))
		if not grid.has(k):
			grid[k] = []
		grid[k].append(Vector2(t[0], t[1]))
	for g in goods:
		var gp: Vector3 = g["pos"]
		var k := Vector2i(floori(gp.x / cell), floori(gp.z / cell))
		if not grid.has(k):
			grid[k] = []
		grid[k].append(Vector2(gp.x, gp.z))
	var plan := ["borovyk", "pidberezovyk", "pidberezovyk", "openky", "openky", "syroizhky", "syroizhky", "lysychky", "mukhomor",
		"ozhyna", "ozhyna", "brusnytsi", "brusnytsi", "chornytsi", "sunytsi", "malyna", "vovchi",
		"romashka", "zvirobii", "chebrets", "myata"]
	var placed := 0
	var tries := 0
	while placed < 170 and tries < 2500:
		tries += 1
		var p := Vector3(rng.randf_range(FAR.position.x, FAR.end.x), 0, rng.randf_range(FAR.position.y, FAR.end.y))
		if Vector2(p.x, p.z).length() > FAR_LIMIT or Vector2(p.x - CENTER.x, p.z - CENTER.z).length() < R:
			continue
		var c := Vector2i(floori(p.x / cell), floori(p.z / cell))
		var ok := true
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for q in grid.get(c + Vector2i(dx, dz), []):
					if (q as Vector2).distance_to(Vector2(p.x, p.z)) < 1.6:
						ok = false
		if not ok:
			continue
		if not grid.has(c):
			grid[c] = []
		grid[c].append(Vector2(p.x, p.z))
		var kind: String = plan[placed % plan.size()]
		var n := Node3D.new()
		n.position = p
		n.rotation.y = rng.randf() * TAU
		add_child(n)
		_make(n, kind, rng)
		var pa := Util.pick_area("forest_item", Vector3(1.0, 0.8, 1.0), Vector3(0, 0.35, 0))
		pa.set_meta("item", goods.size())
		n.add_child(pa)
		goods.append({"node": n, "kind": kind, "pos": p, "taken": false})
		placed += 1


static func in_east(q: Vector2, pad := 0.0) -> bool:
	## Грибний ліс на сході (як in_east_forest у world_outer.gd).
	if q.y < -102.0 + pad or q.y > 72.0 - pad or q.x > 163.0 - pad:
		return false
	if q.x < 103.0 - (q.y + 102.0) * 0.1437 + pad:
		return false
	return not Rect2(69.0, -23.0, 32.0, 30.0).has_point(q)


func _east_road_near(q: Vector2, w: float) -> bool:
	var pts := [Vector2(71.0, 5.0), Vector2(100.0, 5.5), Vector2(112.0, 0.0), Vector2(118.0, -10.0), Vector2(121.0, -16.0)]
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var ba: Vector2 = pts[i + 1] - a
		if q.distance_to(a + ba * clampf((q - a).dot(ba) / ba.dot(ba), 0.0, 1.0)) < w:
			return true
	return false


func _east_goods(tree_spots: Array) -> void:
	## Грибний ліс на сході: багато грибів, кущі малини, ягоди й трави; земля в мохових подушках, голках і шишках.
	var rng := RandomNumberGenerator.new()
	rng.seed = 79
	var cell := 2.0
	var grid := {}
	for t in tree_spots:
		if t[0] < 70.0:
			continue
		var k := Vector2i(floori(t[0] / cell), floori(t[1] / cell))
		if not grid.has(k):
			grid[k] = []
		grid[k].append(Vector2(t[0], t[1]))
	var plan := ["borovyk", "malynnyk", "pidosykovyk", "maslyuk", "chornytsi", "lysychky", "malynnyk", "syroizhky", "romashka",
		"borovyk", "ryzhyk", "maslyuk", "sunytsi", "pidberezovyk", "malynnyk", "openky", "zvirobii", "brusnytsi", "lysychky",
		"mukhomor", "paporot", "chebrets", "pidosykovyk", "malynnyk", "chornytsi", "dzvinochky", "maslyuk", "ryzhyk", "myata",
		"borovyk", "paporot", "ozhyna", "syroizhky", "deryvii", "malyna", "poganka", "lysychky", "pidberezovyk", "vovchi", "paporot"]
	var placed := 0
	var tries := 0
	while placed < 240 and tries < 4000:
		tries += 1
		var p := Vector3.ZERO
		if placed < 40:
			var a := rng.randf() * TAU
			p = EAST_C + Vector3(cos(a), 0, sin(a)) * rng.randf_range(6.5, 22.0)      # біля галявини — щоб було що збирати одразу
		else:
			p = Vector3(rng.randf_range(78.0, 163.0), 0, rng.randf_range(-102.0, 72.0))
		var q := Vector2(p.x, p.z)
		if not in_east(q, 1.5) or _east_road_near(q, 2.2) or q.distance_to(Vector2(EAST_C.x, EAST_C.z)) < 6.0:
			continue
		var c := Vector2i(floori(p.x / cell), floori(p.z / cell))
		var ok := true
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for o in grid.get(c + Vector2i(dx, dz), []):
					if (o as Vector2).distance_to(q) < 1.5:
						ok = false
		if not ok:
			continue
		if not grid.has(c):
			grid[c] = []
		grid[c].append(q)
		var kind: String = plan[placed % plan.size()]
		var n := Node3D.new()
		n.position = p
		n.rotation.y = rng.randf() * TAU
		add_child(n)
		_make(n, kind, rng)
		var pa := Util.pick_area("forest_item", Vector3(1.0, 0.8, 1.0) if kind != "malynnyk" else Vector3(1.2, 1.4, 1.2), Vector3(0, 0.35, 0) if kind != "malynnyk" else Vector3(0, 0.65, 0))
		pa.set_meta("item", goods.size())
		n.add_child(pa)
		goods.append({"node": n, "kind": kind, "pos": p, "taken": false})
		placed += 1
	# мохові подушки, плями соснових голок і шишки
	var moss_a := _mat(Color(0.2, 0.38, 0.12), 1.0)
	var moss_b := _mat(Color(0.3, 0.47, 0.15), 1.0)
	var needles := _mat(Color(0.55, 0.37, 0.18), 1.0)
	var cone_m := _mat(Color(0.45, 0.28, 0.14), 0.9)
	var i := 0
	var t2 := 0
	while i < 230 and t2 < 3000:
		t2 += 1
		var q3 := Vector3(rng.randf_range(78.0, 163.0), 0, rng.randf_range(-102.0, 72.0))
		if not in_east(Vector2(q3.x, q3.z), 0.5) or _east_road_near(Vector2(q3.x, q3.z), 2.0):
			continue
		i += 1
		match i % 4:
			0, 1:
				var mc := _ball(0.5, moss_a if i % 3 else moss_b, q3, Vector3(rng.randf_range(1.2, 2.6), 0.18, rng.randf_range(1.2, 2.6)))
				mc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mc)
			2:
				var nd := Util.cyl(rng.randf_range(1.0, 2.2), rng.randf_range(1.0, 2.2), 0.02, needles, q3 + Vector3(0, 0.035, 0))
				nd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(nd)
			3:
				for k in 3:
					var cn := _ball(0.05, cone_m, q3 + Vector3(rng.randf_range(-0.6, 0.6), 0.04, rng.randf_range(-0.6, 0.6)), Vector3(0.8, 0.8, 1.5))
					cn.rotation.y = rng.randf() * TAU
					cn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					add_child(cn)
	# пеньки з мохом і повалені замшілі колоди
	var bark := _mat(Color(0.4, 0.28, 0.18), 0.95)
	var cut := _mat(Color(0.8, 0.66, 0.45), 0.9)
	var s := 0
	var t3 := 0
	while s < 22 and t3 < 600:
		t3 += 1
		var q4 := Vector3(rng.randf_range(80.0, 161.0), 0, rng.randf_range(-100.0, 70.0))
		if not in_east(Vector2(q4.x, q4.z), 2.0) or _east_road_near(Vector2(q4.x, q4.z), 3.0):
			continue
		s += 1
		if s % 4 == 0:
			var lg := Util.cyl(0.24, 0.28, rng.randf_range(3.0, 5.0), bark, q4 + Vector3(0, 0.25, 0))
			lg.rotation = Vector3(0, rng.randf() * TAU, PI / 2.0)
			add_child(lg)
			var lm := _ball(0.5, moss_b, q4 + Vector3(0, 0.42, 0), Vector3(1.4, 0.25, 1.4))
			lm.rotation.y = lg.rotation.y
			add_child(lm)
			Obstacles.add_outer(q4.x, q4.z, 1.4, 0.6)
		else:
			add_child(Util.cyl(0.28, 0.34, 0.45, bark, q4 + Vector3(0, 0.22, 0)))
			add_child(Util.cyl(0.28, 0.28, 0.02, cut, q4 + Vector3(0, 0.46, 0)))
			add_child(_ball(0.5, moss_a, q4 + Vector3(0, 0.47, 0), Vector3(0.5, 0.12, 0.5)))
			Obstacles.add_outer(q4.x, q4.z, 0.4, 0.5)


func _rasp(n: Node3D, rng: RandomNumberGenerator) -> void:
	## Кущ малини: високі стебла, листя й червоні ягоди (ягоди — у вузлі berries, щоб зникали, коли зібрали).
	var cane := _mat(Color(0.42, 0.3, 0.2), 0.85)
	var leaf := _mat(Color(0.27, 0.5, 0.2), 0.85)
	var leaf2 := _mat(Color(0.33, 0.56, 0.24), 0.85)
	var bm := _mat(Color(0.86, 0.13, 0.32), 0.35)
	var berries := Node3D.new()
	berries.name = "berries"
	n.add_child(berries)
	for k in 7:
		var o := Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))
		var h := rng.randf_range(0.85, 1.35)
		var tilt := Vector3(o.x, 0, o.z).normalized() * rng.randf_range(0.1, 0.3) if o.length() > 0.01 else Vector3.ZERO
		var top := o + Vector3(tilt.x, h, tilt.z)
		var st := Util.cyl(0.011, 0.016, h, cane, (o + top) * 0.5)
		st.basis = Basis(Quaternion(Vector3.UP, (top - o).normalized()))
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(st)
		for j in 3:
			var f := 0.45 + j * 0.25
			var lp := o.lerp(top, f)
			n.add_child(_ball(0.14, leaf if (j + k) % 2 else leaf2, lp + Vector3(rng.randf_range(-0.06, 0.06), 0, rng.randf_range(-0.06, 0.06)), Vector3(1.2, 0.6, 1.2)))
			for b in 2:
				var a := rng.randf() * TAU
				berries.add_child(_ball(0.03, bm, lp + Vector3(cos(a) * 0.13, -0.05, sin(a) * 0.13)))


func _fern(n: Node3D, rng: RandomNumberGenerator) -> void:
	## Папороть: розкидисті перисті листки.
	var lm := _mat(Color(0.24, 0.48, 0.18), 0.85)
	var lm2 := _mat(Color(0.3, 0.55, 0.22), 0.85)
	for k in 8:
		var pv := Node3D.new()
		pv.rotation.y = k * TAU / 8.0 + rng.randf_range(-0.2, 0.2)
		n.add_child(pv)
		var ln := rng.randf_range(0.55, 0.8)
		var fr := Util.box(Vector3(0.05, 0.012, ln), lm, Vector3(0, 0.22, ln * 0.45))
		fr.rotation.x = -0.55
		fr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pv.add_child(fr)
		for j in 5:
			var z := ln * (0.15 + j * 0.16)
			var w := 0.26 * (1.0 - j * 0.15)
			var pin := Util.box(Vector3(w, 0.008, 0.07), lm2, Vector3(0, 0.22 + z * 0.55 - ln * 0.25, z * 0.85))
			pin.rotation.x = -0.55
			pin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pv.add_child(pin)


func _north_goods(tree_spots: Array) -> void:
	## Темний ліс: найбільше різних трав, а ще гриби й ягоди; журавлина, морошка й болотні трави — біля болота.
	var rng := RandomNumberGenerator.new()
	rng.seed = 80
	var cell := 2.0
	var grid := {}
	for t in tree_spots:
		if Vector2(t[0] - CENTER.x, t[1] - CENTER.z).length() > R + 6.0:
			continue
		var k := Vector2i(floori(t[0] / cell), floori(t[1] / cell))
		if not grid.has(k):
			grid[k] = []
		grid[k].append(Vector2(t[0], t[1]))
	for g in goods:
		var gp: Vector3 = g["pos"]
		var k2 := Vector2i(floori(gp.x / cell), floori(gp.z / cell))
		if not grid.has(k2):
			grid[k2] = []
		grid[k2].append(Vector2(gp.x, gp.z))
	var plan := ["materynka", "kozlyak", "valeriana", "volnushka", "polyn", "hruzd", "podorozhnyk", "pechytsia", "kropyva", "smorchok",
		"pustyrnyk", "dozhdovyk", "tsmyn", "lopukh", "chystotil", "zolototysiachnyk", "zhyvokist", "shypshyna", "kalyna", "borovyk",
		"romashka", "zvirobii", "chebrets", "myata", "deryvii", "dzvinochky", "maslyuk", "pidberezovyk", "ozhyna", "brusnytsi",
		"ryzhyk", "openky", "chornytsi", "mukhomor", "poganka", "paporot", "syroizhky", "lysychky", "paporot", "malynnyk", "vovchi", "paporot"]
	var wet := ["zhuravlyna", "moroshka", "kaliuzhnytsia", "vakhta", "paporot", "kropyva", "zhuravlyna", "moroshka", "kaliuzhnytsia", "paporot"]
	var placed := 0
	var tries := 0
	while placed < 330 and tries < 9000:
		tries += 1
		var is_wet := placed % 6 == 5
		var p := Vector3.ZERO
		if is_wet:
			var a := rng.randf() * TAU
			p = SWAMP_C + Vector3(cos(a), 0, sin(a)) * rng.randf_range(10.0, 30.0)
		else:
			var a2 := rng.randf() * TAU
			var d := sqrt(rng.randf()) * (R - 2.0)
			p = CENTER + Vector3(cos(a2) * d, 0, sin(a2) * d)
		var sd := swamp_sd(p)
		if (is_wet and (sd < 0.8 or sd > 8.0)) or (not is_wet and sd < 3.0):
			continue
		if Vector2(p.x, p.z).length() > FAR_LIMIT:
			continue
		var q := Vector2(p.x, p.z)
		var c := Vector2i(floori(p.x / cell), floori(p.z / cell))
		var ok := true
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for o in grid.get(c + Vector2i(dx, dz), []):
					if (o as Vector2).distance_to(q) < 1.5:
						ok = false
		if not ok:
			continue
		if not grid.has(c):
			grid[c] = []
		grid[c].append(q)
		var kind: String = wet[(placed / 6) % wet.size()] if is_wet else plan[placed % plan.size()]
		var n := Node3D.new()
		n.position = p
		n.rotation.y = rng.randf() * TAU
		add_child(n)
		_make(n, kind, rng)
		var big := kind in ["shypshyna", "kalyna", "malynnyk"]
		var pa := Util.pick_area("forest_item", Vector3(1.2, 1.4, 1.2) if big else Vector3(1.0, 0.8, 1.0), Vector3(0, 0.65, 0) if big else Vector3(0, 0.35, 0))
		pa.set_meta("item", goods.size())
		n.add_child(pa)
		goods.append({"node": n, "kind": kind, "pos": p, "taken": false})
		placed += 1


func _north_decor(tree_spots: Array) -> void:
	## Темний ліс: багато кущів (одним MultiMesh), густий мох, голки, шишки, замшілі колоди.
	var rng := RandomNumberGenerator.new()
	rng.seed = 81
	var bm := SphereMesh.new()
	bm.radius = 1.0
	bm.height = 1.5
	bm.radial_segments = 8
	bm.rings = 4
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	var pts: Array = []
	var tries := 0
	while pts.size() < 420 and tries < 6000:
		tries += 1
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * (R - 1.0)
		var p := CENTER + Vector3(cos(a) * d, 0, sin(a) * d)
		if swamp_sd(p) < 1.5 or Vector2(p.x, p.z).length() > FAR_LIMIT:
			continue
		var bad := false
		for t in tree_spots:
			if absf(t[0] - p.x) < 1.2 and absf(t[1] - p.z) < 1.2:
				bad = true
				break
		if bad:
			continue
		pts.append(p)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = bm
	mm.instance_count = pts.size()
	for i in pts.size():
		var sc := rng.randf_range(0.55, 1.25)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc * rng.randf_range(0.9, 1.5), sc * rng.randf_range(0.7, 1.1), sc * rng.randf_range(0.9, 1.5)))
		mm.set_instance_transform(i, Transform3D(b, (pts[i] as Vector3) + Vector3(0, 0.45 * sc, 0)))
		mm.set_instance_color(i, Color(0.08, 0.2, 0.07).lerp(Color(0.2, 0.34, 0.1), rng.randf()))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.visibility_range_end = 200.0
	mmi.visibility_range_end_margin = 20.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(mmi)
	# мох, голки, шишки
	var moss_a := _mat(Color(0.1, 0.24, 0.07), 1.0)
	var moss_b := _mat(Color(0.18, 0.32, 0.1), 1.0)
	var nd := _mat(Color(0.32, 0.2, 0.1), 1.0)
	var cone_m := _mat(Color(0.34, 0.21, 0.1), 0.9)
	var i := 0
	var t2 := 0
	while i < 260 and t2 < 4000:
		t2 += 1
		var a := rng.randf() * TAU
		var q := CENTER + Vector3(cos(a), 0, sin(a)) * sqrt(rng.randf()) * (R - 2.0)
		if swamp_sd(q) < 1.0 or Vector2(q.x, q.z).length() > FAR_LIMIT:
			continue
		i += 1
		match i % 4:
			0, 1:
				var mc := _ball(0.5, moss_a if i % 3 else moss_b, q, Vector3(rng.randf_range(1.2, 2.8), 0.18, rng.randf_range(1.2, 2.8)))
				mc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mc)
			2:
				var c2 := Util.cyl(rng.randf_range(1.0, 2.4), rng.randf_range(1.0, 2.4), 0.02, nd, q + Vector3(0, 0.035, 0))
				c2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(c2)
			3:
				for k in 3:
					var cn := _ball(0.05, cone_m, q + Vector3(rng.randf_range(-0.6, 0.6), 0.04, rng.randf_range(-0.6, 0.6)), Vector3(0.8, 0.8, 1.5))
					cn.rotation.y = rng.randf() * TAU
					cn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					add_child(cn)
	# повалені замшілі колоди
	var bark := _mat(Color(0.3, 0.22, 0.15), 0.95)
	var s := 0
	var t3 := 0
	while s < 18 and t3 < 600:
		t3 += 1
		var a := rng.randf() * TAU
		var q4 := CENTER + Vector3(cos(a), 0, sin(a)) * rng.randf_range(4.0, R - 3.0)
		if swamp_sd(q4) < 3.0 or Vector2(q4.x, q4.z).length() > FAR_LIMIT:
			continue
		s += 1
		var lg := Util.cyl(0.26, 0.32, rng.randf_range(3.5, 6.0), bark, q4 + Vector3(0, 0.28, 0))
		lg.rotation = Vector3(0, rng.randf() * TAU, PI / 2.0)
		add_child(lg)
		var lm := _ball(0.5, moss_b, q4 + Vector3(0, 0.5, 0), Vector3(1.6, 0.25, 1.4))
		lm.rotation.y = lg.rotation.y
		add_child(lm)
		Obstacles.add_outer(q4.x, q4.z, 1.5, 0.6)


func _make(n: Node3D, kind: String, rng: RandomNumberGenerator) -> void:
	match kind:
		"materynka":
			_herb(n, Color(0.3, 0.5, 0.25), Color(0.8, 0.45, 0.7), Color(0.7, 0.3, 0.6), 10, 0.3, rng)
		"valeriana":
			_herb(n, Color(0.32, 0.5, 0.26), Color(0.95, 0.8, 0.85), Color(0.9, 0.65, 0.75), 7, 0.62, rng)
		"polyn":
			_herb(n, Color(0.55, 0.62, 0.5), Color(0.75, 0.8, 0.55), Color(0.6, 0.65, 0.4), 9, 0.55, rng)
		"podorozhnyk":
			_herb(n, Color(0.3, 0.5, 0.2), Color(0.45, 0.35, 0.2), Color(0.4, 0.3, 0.15), 8, 0.3, rng)
			n.add_child(_ball(0.2, _mat(Color(0.3, 0.52, 0.2), 0.8), Vector3(0, 0.04, 0), Vector3(1.4, 0.18, 1.4)))
		"kropyva":
			_herb(n, Color(0.18, 0.42, 0.14), Color(0.25, 0.5, 0.18), Color(0.2, 0.4, 0.15), 10, 0.5, rng)
		"pustyrnyk":
			_herb(n, Color(0.35, 0.5, 0.28), Color(0.8, 0.5, 0.7), Color(0.65, 0.35, 0.55), 7, 0.7, rng)
		"tsmyn":
			_herb(n, Color(0.35, 0.5, 0.25), Color(0.98, 0.88, 0.3), Color(0.9, 0.7, 0.1), 7, 0.3, rng)
		"lopukh":
			_herb(n, Color(0.25, 0.45, 0.18), Color(0.55, 0.3, 0.55), Color(0.45, 0.2, 0.45), 5, 0.8, rng)
			for k in 3:
				n.add_child(_ball(0.3, _mat(Color(0.24, 0.44, 0.17), 0.8), Vector3(rng.randf_range(-0.2, 0.2), 0.12 + k * 0.05, rng.randf_range(-0.2, 0.2)), Vector3(1.2, 0.15, 1.0)))
		"chystotil":
			_herb(n, Color(0.3, 0.5, 0.22), Color(0.98, 0.9, 0.2), Color(0.95, 0.75, 0.1), 7, 0.42, rng)
		"kaliuzhnytsia":
			_herb(n, Color(0.3, 0.5, 0.2), Color(0.98, 0.85, 0.15), Color(0.9, 0.7, 0.1), 8, 0.25, rng)
		"vakhta":
			_herb(n, Color(0.28, 0.5, 0.3), Color(0.97, 0.9, 0.92), Color(0.9, 0.6, 0.7), 6, 0.3, rng)
		"zolototysiachnyk":
			_herb(n, Color(0.32, 0.5, 0.25), Color(0.9, 0.45, 0.6), Color(0.8, 0.3, 0.5), 8, 0.28, rng)
		"zhyvokist":
			_herb(n, Color(0.28, 0.45, 0.22), Color(0.5, 0.35, 0.75), Color(0.4, 0.25, 0.65), 6, 0.6, rng)
		"shypshyna":
			_bush(n, Color(0.24, 0.45, 0.18), Color(0.9, 0.15, 0.1), 0.6, 0.04, 14, rng)
		"kalyna":
			_bush(n, Color(0.22, 0.42, 0.16), Color(0.8, 0.05, 0.1), 0.7, 0.045, 16, rng)
		"zhuravlyna":
			_bush(n, Color(0.17, 0.34, 0.14), Color(0.78, 0.06, 0.12), 0.22, 0.03, 16, rng)
		"moroshka":
			_bush(n, Color(0.28, 0.5, 0.2), Color(0.95, 0.62, 0.12), 0.25, 0.035, 10, rng)
		"kozlyak":
			_mushroom(n, Color(0.55, 0.38, 0.12), Color(0.85, 0.8, 0.5), 0.1, 0.14, rng, 0)
		"volnushka":
			_mushroom(n, Color(0.9, 0.62, 0.6), Color(0.95, 0.85, 0.8), 0.12, 0.1, rng, 0)
		"hruzd":
			_mushroom(n, Color(0.93, 0.92, 0.82), Color(0.95, 0.93, 0.85), 0.16, 0.1, rng, 0)
		"pechytsia":
			_mushroom(n, Color(0.95, 0.93, 0.88), Color(0.93, 0.9, 0.85), 0.11, 0.12, rng, 0)
		"dozhdovyk":
			n.add_child(_ball(0.1, _mat(Color(0.93, 0.9, 0.82), 0.8), Vector3(0, 0.1, 0), Vector3(1, 0.9, 1)))
		"smorchok":
			_mushroom(n, Color(0.4, 0.3, 0.15), Color(0.88, 0.85, 0.7), 0.07, 0.13, rng, 0)
		"pidosykovyk":
			_mushroom(n, Color(0.88, 0.38, 0.1), Color(0.92, 0.9, 0.85), 0.15, 0.26, rng, 3)
		"maslyuk":
			for k in 3:
				var c := Node3D.new()
				c.position = Vector3(rng.randf_range(-0.18, 0.18), 0, rng.randf_range(-0.18, 0.18))
				n.add_child(c)
				_mushroom(c, Color(0.42, 0.26, 0.12), Color(0.92, 0.82, 0.5), 0.08, rng.randf_range(0.07, 0.11), rng, 0)
		"ryzhyk":
			for k in 2:
				var c := Node3D.new()
				c.position = Vector3(rng.randf_range(-0.16, 0.16), 0, rng.randf_range(-0.16, 0.16))
				n.add_child(c)
				_mushroom(c, Color(0.95, 0.5, 0.15), Color(0.95, 0.6, 0.3), 0.09, 0.08, rng, 0)
		"poganka":
			_mushroom(n, Color(0.82, 0.86, 0.68), Color(0.96, 0.96, 0.92), 0.13, 0.22, rng, 0)
		"malynnyk":
			_rasp(n, rng)
		"paporot":
			_fern(n, rng)
		"deryvii":
			_herb(n, Color(0.3, 0.5, 0.22), Color(0.96, 0.95, 0.9), Color(0.9, 0.9, 0.85), 8, 0.42, rng)
		"dzvinochky":
			_herb(n, Color(0.3, 0.52, 0.24), Color(0.45, 0.4, 0.85), Color(0.35, 0.3, 0.75), 6, 0.38, rng)
		"borovyk":
			_mushroom(n, Color(0.5, 0.3, 0.15), Color(0.95, 0.92, 0.82), 0.16, 0.2, rng, 1)
		"lysychky":
			for k in 4:
				var c := Node3D.new()
				c.position = Vector3(rng.randf_range(-0.18, 0.18), 0, rng.randf_range(-0.18, 0.18))
				n.add_child(c)
				_mushroom(c, Color(0.98, 0.65, 0.12), Color(0.98, 0.72, 0.25), 0.06, 0.08, rng, 0)
		"mukhomor":
			_mushroom(n, Color(0.85, 0.08, 0.06), Color(0.97, 0.95, 0.9), 0.15, 0.24, rng, 2)
		"sunytsi":
			_bush(n, Color(0.3, 0.55, 0.2), Color(0.9, 0.1, 0.12), 0.35, 0.03, 14, rng)
		"malyna":
			_bush(n, Color(0.26, 0.5, 0.2), Color(0.85, 0.15, 0.35), 0.55, 0.035, 16, rng)
		"chornytsi":
			_bush(n, Color(0.22, 0.42, 0.2), Color(0.2, 0.22, 0.55), 0.32, 0.03, 18, rng)
		"pidberezovyk":
			_mushroom(n, Color(0.45, 0.33, 0.22), Color(0.9, 0.88, 0.84), 0.13, 0.26, rng, 3)
		"openky":
			for k in 6:
				var c := Node3D.new()
				c.position = Vector3(rng.randf_range(-0.16, 0.16), 0, rng.randf_range(-0.16, 0.16))
				n.add_child(c)
				_mushroom(c, Color(0.78, 0.55, 0.28), Color(0.9, 0.82, 0.62), 0.05, rng.randf_range(0.08, 0.13), rng, 0)
		"syroizhky":
			var sc: Color = [Color(0.85, 0.2, 0.25), Color(0.85, 0.45, 0.55), Color(0.45, 0.6, 0.3), Color(0.8, 0.65, 0.3)][rng.randi() % 4]
			for k in 2:
				var c := Node3D.new()
				c.position = Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
				n.add_child(c)
				_mushroom(c, sc, Color(0.97, 0.96, 0.93), 0.11, 0.12, rng, 0)
		"ozhyna":
			_bush(n, Color(0.22, 0.4, 0.18), Color(0.12, 0.07, 0.16), 0.6, 0.04, 16, rng)
		"brusnytsi":
			_bush(n, Color(0.16, 0.36, 0.16), Color(0.82, 0.08, 0.14), 0.28, 0.025, 18, rng)
		"vovchi":
			_bush(n, Color(0.3, 0.48, 0.24), Color(1.0, 0.12, 0.05), 0.45, 0.035, 12, rng)
		"romashka":
			_herb(n, Color(0.35, 0.58, 0.25), Color(0.98, 0.98, 0.95), Color(0.98, 0.8, 0.15), 7, 0.35, rng)
		"zvirobii":
			_herb(n, Color(0.3, 0.5, 0.2), Color(0.98, 0.82, 0.1), Color(0.95, 0.65, 0.05), 6, 0.5, rng)
		"chebrets":
			_herb(n, Color(0.32, 0.45, 0.25), Color(0.7, 0.45, 0.8), Color(0.6, 0.35, 0.7), 9, 0.18, rng)
		"myata":
			_herb(n, Color(0.3, 0.62, 0.32), Color(0.4, 0.72, 0.4), Color(0.75, 0.65, 0.88), 8, 0.28, rng)


func _herb(n: Node3D, stem_c: Color, petal_c: Color, mid_c: Color, count: int, h: float, rng: RandomNumberGenerator) -> void:
	## Пучок трави: тонкі стебельця з квіточками.
	var sm := _mat(stem_c, 0.85)
	var pm := _mat(petal_c, 0.6)
	var cm := _mat(mid_c, 0.5)
	for k in count:
		var hh := h * rng.randf_range(0.7, 1.15)
		var o := Vector3(rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.15, 0.15))
		var st := Util.cyl(0.008, 0.012, hh, sm, o + Vector3(0, hh * 0.5, 0))
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(st)
		n.add_child(_ball(0.035, pm, o + Vector3(0, hh, 0), Vector3(1, 0.45, 1)))
		n.add_child(_ball(0.014, cm, o + Vector3(0, hh + 0.012, 0)))
	n.add_child(_ball(0.12, sm, Vector3(0, 0.05, 0), Vector3(1.3, 0.5, 1.3)))


func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var key := "%s_%.2f" % [c.to_html(), rough]
	if not _mats.has(key):
		_mats[key] = Util.mat(c, rough)
	return _mats[key]


func _ball(r: float, m: Material, pos := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	## Кулька зі спільним мешем — дрібні ягідки й квіточки легші для телефона.
	if not _balls.has(r):
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 8 if r < 0.06 else 14
		sm.rings = 4 if r < 0.06 else 7
		_balls[r] = sm
	return Util.mesh(_balls[r], m, pos, Vector3.ZERO, scl)


func _mushroom(n: Node3D, cap_c: Color, stem_c: Color, cap_r: float, stem_h: float, rng: RandomNumberGenerator, dots: int) -> void:
	var stem := Util.cyl(cap_r * 0.35, cap_r * 0.45, stem_h, Util.mat(stem_c, 0.8), Vector3(0, stem_h * 0.5, 0))
	n.add_child(stem)
	var cap := Util.sphere(cap_r, Util.mat(cap_c, 0.55), Vector3(0, stem_h, 0), Vector3(1.0, 0.6, 1.0))
	cap.rotation.z = rng.randf_range(-0.15, 0.15)
	n.add_child(cap)
	if dots == 3:
		var dm := _mat(Color(0.15, 0.13, 0.12), 0.9)
		for k in 6:
			var a := rng.randf() * TAU
			n.add_child(_ball(cap_r * 0.07, dm, Vector3(cos(a) * cap_r * 0.4, rng.randf_range(0.2, 0.85) * stem_h, sin(a) * cap_r * 0.4)))
	if dots == 2:
		var wm := Util.mat(Color(1, 1, 1), 0.7)
		for k in 7:
			var a := rng.randf() * TAU
			var y := rng.randf_range(0.35, 0.9)
			var d := Vector3(cos(a) * sqrt(1.0 - y * y), y * 0.6, sin(a) * sqrt(1.0 - y * y))
			n.add_child(Util.sphere(cap_r * 0.14, wm, Vector3(0, stem_h, 0) + d * cap_r, Vector3(1, 0.5, 1)))


func _bush(n: Node3D, leaf_c: Color, berry_c: Color, size: float, br: float, count: int, rng: RandomNumberGenerator) -> void:
	var lm := Util.mat(leaf_c, 0.85)
	for k in 4:
		var o := Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25)) * size * 2.0
		n.add_child(Util.sphere(size * rng.randf_range(0.55, 0.8), lm, o + Vector3(0, size * 0.55, 0), Vector3(1, 0.75, 1)))
	var bm := Util.mat(berry_c, 0.35)
	var berries := Node3D.new()
	berries.name = "berries"
	n.add_child(berries)
	for k in count:
		var a := rng.randf() * TAU
		var y := rng.randf_range(-0.1, 0.8)
		var d := Vector3(cos(a) * sqrt(1.0 - y * y), y * 0.75, sin(a) * sqrt(1.0 - y * y))
		berries.add_child(Util.sphere(br, bm, Vector3(0, size * 0.55, 0) + d * size * 0.78))


func _process(_d: float) -> void:
	var d := int(Game.state.get("day", 1))
	if d != _last_day:
		if _last_day != -1:
			for g in goods:
				_set_taken(g, false)
		_last_day = d


func _set_taken(g: Dictionary, on: bool) -> void:
	g["taken"] = on
	var n: Node3D = g["node"]
	var b := n.get_node_or_null("berries")
	if b:
		b.visible = not on               # кущик лишається, ягоди зникають
	else:
		n.visible = not on


func can_take(i: int) -> bool:
	var g: Dictionary = goods[i]
	return not g["taken"] and KINDS[g["kind"]][1]


func take(i: int) -> int:
	if not can_take(i):
		return 0
	_set_taken(goods[i], true)
	return 1


func label(i: int) -> String:
	return KINDS[goods[i]["kind"]][0]


func kind_color(i: int) -> Color:
	## Колір плоду — щоб у кошику лежали саме ті гриби чи ягоди, які зібрали.
	if EXTRA_COL.has(goods[i]["kind"]):
		return EXTRA_COL[goods[i]["kind"]]
	match String(goods[i]["kind"]):
		"borovyk":
			return Color(0.55, 0.35, 0.18)
		"lysychky":
			return Color(0.98, 0.65, 0.12)
		"sunytsi":
			return Color(0.9, 0.1, 0.12)
		"malyna":
			return Color(0.85, 0.15, 0.35)
		"chornytsi":
			return Color(0.2, 0.22, 0.55)
		"pidberezovyk":
			return Color(0.45, 0.33, 0.22)
		"openky":
			return Color(0.78, 0.55, 0.28)
		"syroizhky":
			return Color(0.85, 0.35, 0.35)
		"ozhyna":
			return Color(0.12, 0.07, 0.16)
		"brusnytsi":
			return Color(0.82, 0.08, 0.14)
		"romashka":
			return Color(0.98, 0.98, 0.95)
		"zvirobii":
			return Color(0.98, 0.82, 0.1)
		"chebrets":
			return Color(0.7, 0.45, 0.8)
		"myata":
			return Color(0.4, 0.72, 0.4)
		"pidosykovyk":
			return Color(0.88, 0.38, 0.1)
		"maslyuk":
			return Color(0.42, 0.26, 0.12)
		"ryzhyk":
			return Color(0.95, 0.5, 0.15)
		"malynnyk":
			return Color(0.86, 0.13, 0.32)
		"deryvii":
			return Color(0.96, 0.95, 0.9)
		"dzvinochky":
			return Color(0.45, 0.4, 0.85)
	return Color(0.6, 0.5, 0.3)


func goods_pos(i: int) -> Vector3:
	return goods[i]["pos"]


func nearest_kinds(from: Vector3, n: int, kinds: Array) -> Array:
	## Найближчі n того, що можна брати, лише вказаних видів (гриби — дідові, ягоди й трави — бабусі).
	var list: Array = []
	for i in goods.size():
		if can_take(i) and String(goods[i]["kind"]) in kinds:
			list.append(i)
	list.sort_custom(func(a, b): return (goods[a]["pos"] as Vector3).distance_to(from) < (goods[b]["pos"] as Vector3).distance_to(from))
	return list.slice(0, n)


func nearest_goods(from: Vector3, n: int) -> Array:
	var list: Array = []
	for i in goods.size():
		if can_take(i):
			list.append(i)
	list.sort_custom(func(a, b): return (goods[a]["pos"] as Vector3).distance_to(from) < (goods[b]["pos"] as Vector3).distance_to(from))
	return list.slice(0, n)
