extends RefCounted
class_name Meadow
## Луки й поля з пакета «Stylized Nature MegaKit» (Quaternius, CC0): низька трава, конюшина, невеликі різнокольорові квіти
## (плямами), подекуди кущі й дерева. Усе малюється MultiMesh-шматками й ховається на відстані (телефон).
## Куди можна ставити — вирішує world_outer.gd (_meadow_ok): без доріг, хат, ферми, води, ріллі, пшениці, лісу.
## Усе налаштовується константами нижче.

const AREA := Rect2(-175.0, -180.0, 345.0, 380.0)      # x, z, ширина, глибина — де розкидаємо (північний ліс — окремо, NorthForest)
const DENSITY := 1.0                                   # усе разом густіше/рідше: 0.6 — легше для телефона, 1.4 — густіше
const CHUNK := 50.0
const FLOWER_TEX := "res://assets/nature/Flowers_%s.png"

# низька трава й конюшина: [модель, скільки, масштаб (від, до), видимість (м), штук у купці]
const GRASS := [
	["Grass_Common_Short", 2600, 0.26, 0.42, 38.0, 3],
	["Grass_Common_Tall", 1500, 0.24, 0.38, 38.0, 3],
	["Grass_Wispy_Tall", 700, 0.20, 0.32, 38.0, 3],
	["Clover_1", 450, 0.5, 0.9, 32.0, 4],
	["Clover_2", 400, 0.5, 0.9, 32.0, 4],
]

# квіти: плями по PER_PATCH квіток одного кольору (трохи інших домішано)
const PATCHES := 900
const PER_PATCH_MIN := 4
const PER_PATCH_MAX := 11
const FLOWER_SCALE_MIN := 0.12                         # квіти невеликі: ~0.3–0.5 м заввишки
const FLOWER_SCALE_MAX := 0.22
const FLOWER_VIS := 42.0
const GROUP_SHARE := 0.10                              # скільки квіток — пучки (важчі за одиночні)
# кольори: [родина (3 — рожева, 4 — жовта), текстура ("" — звичайна, blue, white), відтінок]
const COLORS := [
	["3", "", Color(1.0, 1.0, 1.0)],                   # рожева
	["3", "", Color(1.0, 0.86, 0.62)],                 # персикова
	["3", "blue", Color(1.0, 1.0, 1.0)],               # блакитна
	["3", "white", Color(1.0, 1.0, 1.0)],              # біла
	["4", "", Color(1.0, 1.0, 1.0)],                   # жовта
	["4", "", Color(1.0, 0.55, 0.28)],                 # помаранчева
	["4", "blue", Color(1.0, 1.0, 1.0)],               # фіолетова
	["4", "white", Color(1.0, 1.0, 1.0)],              # кремова
]

# кущі: [модель, скільки, масштаб (від, до)]
const BUSHES := [
	["Bush_Common_Flowers", 110, 0.9, 1.5],       # зелений кущ із квітами (Bush_Common у пакеті червонувато-осінній — лише в лісі)
]
const BUSH_VIS := 90.0

# дерева: [модель, висота моделі, висота в полі (від, до), вага]
const TREES := [
	["CommonTree_3", 9.43, 8.0, 11.0, 12],
	["CommonTree_4", 9.44, 8.0, 11.0, 12],
	["CommonTree_5", 7.01, 7.0, 10.0, 12],
	["Pine_5", 8.72, 10.0, 14.0, 9],
	["Pine_4", 10.24, 11.0, 15.0, 7],
	["TwistedTree_2", 18.95, 12.0, 15.0, 2],
]
const TREE_COUNT := 60
const TREE_GAP := 8.0                                  # мінімальна відстань між новими деревами
const TREE_VIS := 170.0

static var _flower_cache := {}


static func build(parent: Node3D, ok: Callable) -> Array:
	## ok(p: Vector3, strict: bool) -> bool. strict = для кущів і дерев (суворіше). Повертає перешкоди [x, z, r, h] для дерев.
	var obst: Array = []
	if not NorthForest.available():
		return obst
	var rng := RandomNumberGenerator.new()
	rng.seed = 5151
	_grass(parent, ok, rng)
	_flowers(parent, ok, rng)
	_bushes(parent, ok, rng)
	_trees(parent, ok, rng, obst)
	return obst


static func _rand_point(rng: RandomNumberGenerator) -> Vector3:
	return Vector3(rng.randf_range(AREA.position.x, AREA.end.x), 0.0, rng.randf_range(AREA.position.y, AREA.end.y))


static func _rot_scale(rng: RandomNumberGenerator, s: float) -> Basis:
	return Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s)


static func _grass(parent: Node3D, ok: Callable, rng: RandomNumberGenerator) -> void:
	for g in GRASS:
		var id: String = g[0]
		var n: int = roundi(float(g[1]) * DENSITY)
		var cl: int = g[5]
		var groups := {}
		var placed := 0
		var tries := 0
		var proto_xf: Transform3D = NorthForest._proto(id)[1]
		while placed < n and tries < n * 10:
			tries += 1
			var c := _rand_point(rng)
			for k in cl:
				if placed >= n:
					break
				var p := c
				if k > 0:
					var ka := rng.randf() * TAU
					var kd := rng.randf_range(0.2, 1.8)
					p = c + Vector3(cos(ka) * kd, 0.0, sin(ka) * kd)
				if not ok.call(p, false):
					continue
				var xf := Transform3D(_rot_scale(rng, rng.randf_range(g[2], g[3])), p) * proto_xf
				NorthForest._add(groups, "%d_%d" % [floori(p.x / CHUNK), floori(p.z / CHUNK)], id, xf, Color.WHITE)
				placed += 1
		NorthForest._emit(parent, groups, g[4], false, false)


static func _flower_mesh(id: String, variant: String) -> Mesh:
	## Копія меша, де лише «квіткова» поверхня читає колір екземпляра (відтінок) і, за потреби, іншу текстуру (blue / white).
	var key := id + "|" + variant
	if _flower_cache.has(key):
		return _flower_cache[key]
	var m: Mesh = (NorthForest._proto(id)[0] as Mesh).duplicate()
	var tex: Texture2D = null
	if variant != "" and ResourceLoader.exists(FLOWER_TEX % variant):
		tex = load(FLOWER_TEX % variant)
	for s in m.get_surface_count():
		var mat := m.surface_get_material(s)
		if not (mat is BaseMaterial3D):
			continue
		var bm := mat as BaseMaterial3D
		var is_flower := bm.resource_name == "Flowers" or (bm.albedo_texture != null and bm.albedo_texture.resource_path.contains("Flowers"))
		if not is_flower:
			continue
		var d := bm.duplicate() as BaseMaterial3D
		d.vertex_color_use_as_albedo = true
		if tex != null:
			d.albedo_texture = tex
		m.surface_set_material(s, d)
	_flower_cache[key] = m
	return m


static func _flowers(parent: Node3D, ok: Callable, rng: RandomNumberGenerator) -> void:
	var groups := {}
	var patches := 0
	var tries := 0
	var want := roundi(PATCHES * DENSITY)
	while patches < want and tries < want * 12:
		tries += 1
		var c := _rand_point(rng)
		if not ok.call(c, false):
			continue
		var base: Array = COLORS[rng.randi() % COLORS.size()]
		var cnt := rng.randi_range(PER_PATCH_MIN, PER_PATCH_MAX)
		var spread := rng.randf_range(0.6, 2.2)
		for k in cnt:
			var p := c + Vector3(rng.randf_range(-spread, spread), 0.0, rng.randf_range(-spread, spread))
			if k > 0 and not ok.call(p, false):
				continue
			var cc: Array = base if rng.randf() < 0.8 else COLORS[rng.randi() % COLORS.size()]
			var grp := rng.randf() < GROUP_SHARE
			var id := "Flower_%s_%s" % [cc[0], "Group" if grp else "Single"]
			var s := rng.randf_range(FLOWER_SCALE_MIN, FLOWER_SCALE_MAX) * (0.8 if grp else 1.0)
			var xf := Transform3D(_rot_scale(rng, s), p) * (NorthForest._proto(id)[1] as Transform3D)
			var tint: Color = cc[2]
			var br := rng.randf_range(0.92, 1.0)
			var key := "%d_%d_%s_%s" % [floori(p.x / CHUNK), floori(p.z / CHUNK), id, cc[1]]
			if not groups.has(key):
				groups[key] = {"mesh": _flower_mesh(id, cc[1]), "items": []}
			(groups[key]["items"] as Array).append([xf, Color(tint.r * br, tint.g * br, tint.b * br)])
		patches += 1
	for key in groups.keys():
		var items: Array = groups[key]["items"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = groups[key]["mesh"]
		mm.instance_count = items.size()
		for i in items.size():
			mm.set_instance_transform(i, items[i][0])
			mm.set_instance_color(i, items[i][1])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = FLOWER_VIS
		mmi.visibility_range_end_margin = 8.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		parent.add_child(mmi)


static func _bushes(parent: Node3D, ok: Callable, rng: RandomNumberGenerator) -> void:
	for b in BUSHES:
		var id: String = b[0]
		var groups := {}
		var placed := 0
		var tries := 0
		var proto_xf: Transform3D = NorthForest._proto(id)[1]
		var want := roundi(float(b[1]) * DENSITY)
		while placed < want and tries < want * 25:
			tries += 1
			var p := _rand_point(rng)
			if not ok.call(p, true):
				continue
			var xf := Transform3D(_rot_scale(rng, rng.randf_range(b[2], b[3])), p) * proto_xf
			NorthForest._add(groups, "%d_%d" % [floori(p.x / CHUNK), floori(p.z / CHUNK)], id, xf, Color.WHITE)
			placed += 1
		NorthForest._emit(parent, groups, BUSH_VIS, false, false)


static func _trees(parent: Node3D, ok: Callable, rng: RandomNumberGenerator, obst: Array) -> void:
	var total := 0
	for t in TREES:
		total += int(t[4])
	var groups := {}
	var placed: Array = []
	var tries := 0
	var want := roundi(TREE_COUNT * DENSITY)
	while placed.size() < want and tries < want * 40:
		tries += 1
		var p := _rand_point(rng)
		if not ok.call(p, true):
			continue
		var near := false
		for q in placed:
			if Vector2(p.x - q.x, p.z - q.z).length() < TREE_GAP:
				near = true
				break
		if near:
			continue
		var w := rng.randi() % total
		var tr: Array = TREES[0]
		for t in TREES:
			w -= int(t[4])
			if w < 0:
				tr = t
				break
		var h := rng.randf_range(tr[2], tr[3])
		var xf := Transform3D(_rot_scale(rng, h / float(tr[1])), p) * (NorthForest._proto(tr[0])[1] as Transform3D)
		var dk := rng.randf_range(0.88, 1.0)
		NorthForest._add(groups, "%d_%d_%s" % [floori(p.x / 80.0), floori(p.z / 80.0), tr[0]], tr[0], xf, Color(dk, dk, dk))
		placed.append(p)
		obst.append([p.x, p.z, 0.5, 6.0])
	NorthForest._emit(parent, groups, TREE_VIS, true, true)
