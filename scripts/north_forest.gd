extends RefCounted
class_name NorthForest
## Північний ліс із пакета «Stylized Nature MegaKit» (Quaternius, CC0 — assets/nature/*.gltf): дерева, кущі, трава, квіти,
## гриби, каміння, камінці, пелюстки й стежка з каменів до хати лісника. Усе малюється через MultiMesh «шматками»
## й ховається на відстані — щоб на телефоні не гальмувало. Позиції дерев беруться зі старого розсадника
## (world_outer.gd → _take_north_trees), тож розстановка, перешкоди й карта лишаються як були.
## Якщо пакета в assets/nature немає — world_outer лишає старі дерева.

const DIR := "res://assets/nature/%s.gltf"
const C := Vector3(-30.0, 0, -388.0)              # центр лісу (FOREST_C у world_outer.gd)
const R := 80.0
const SWAMP_C := Vector3(-24.0, 0, -394.0)
const Z_MAX := -308.0                              # усе північніше — північний (дальній) ліс за пшеничним полем
const DARK_R := 83.0                               # у цьому колі ліс темний і густий; далі — світліший
const CHUNK := 80.0                                # розмір шматка для MultiMesh

# стежка з каменів від південного узлісся до хати лісника (кінець — біля ґанку)
const PATH := [Vector2(-30.0, -309.0), Vector2(-28.0, -324.0), Vector2(-25.5, -338.0), Vector2(-23.5, -350.0), Vector2(-22.5, -359.8)]
const PATH_CLEAR := 2.8                            # вільна від дерев смуга (від осі стежки)

# дерева: [модель, висота моделі, висота в густому лісі (від, до), вага]
const TREES := [
	["Pine_5", 8.72, 12.0, 17.0, 24],
	["Pine_4", 10.24, 13.0, 18.0, 18],
	["Pine_2", 7.38, 11.0, 16.0, 14],
	["CommonTree_5", 7.01, 9.0, 12.0, 12],
	["CommonTree_3", 9.43, 10.0, 13.0, 12],
	["CommonTree_4", 9.44, 10.0, 13.5, 11],
	["TwistedTree_2", 18.95, 15.0, 19.0, 3],
	["DeadTree_5", 16.44, 12.0, 16.0, 2],
	["DeadTree_3", 13.28, 10.0, 14.0, 2],
]
const FAR_SCALE := 0.75                            # дерева за межею густого лісу — нижчі (як було)
const DARK_MIN := 0.60                             # яскравість дерев у темному лісі (від, до)
const DARK_MAX := 0.76
const TREE_VIS := 230.0

# підлісок і дрібниці: [модель, скільки всього, масштаб (від, до), видимість (м), штук у купці, тіні]
const GROUND := [
	["Grass_Common_Tall", 520, 0.25, 0.45, 45.0, 1],
	["Grass_Wispy_Tall", 380, 0.25, 0.45, 45.0, 1],
	["Grass_Common_Short", 520, 0.30, 0.50, 45.0, 1],
	["Fern_1", 420, 0.22, 0.38, 60.0, 1],
	["Plant_1_Big", 170, 0.30, 0.50, 60.0, 1],
	["Plant_7_Big", 190, 1.0, 1.8, 50.0, 1],
	["Clover_1", 200, 0.8, 1.3, 40.0, 4],
	["Clover_2", 150, 0.8, 1.3, 40.0, 4],
	["Flower_3_Group", 150, 0.30, 0.50, 50.0, 4],
	["Flower_4_Group", 120, 0.30, 0.45, 50.0, 4],
	["Flower_3_Single", 160, 0.30, 0.50, 50.0, 5],
	["Flower_4_Single", 160, 0.30, 0.50, 50.0, 5],
	["Bush_Common", 170, 0.9, 1.6, 90.0, 1],
	["Bush_Common_Flowers", 90, 0.9, 1.5, 90.0, 1],
	["Mushroom_Common", 70, 0.7, 1.4, 45.0, 3],
	["Mushroom_Laetiporus", 12, 0.35, 0.6, 45.0, 1],
	["Rock_Medium_1", 22, 0.45, 1.0, 130.0, 1],
	["Rock_Medium_2", 22, 0.45, 1.0, 130.0, 1],
	["Rock_Medium_3", 18, 0.45, 1.0, 130.0, 1],
	["Pebble_Round_1", 150, 0.9, 1.7, 45.0, 5],
	["Pebble_Round_3", 150, 0.9, 1.7, 45.0, 5],
	["Pebble_Square_2", 140, 0.9, 1.7, 45.0, 5],
	["Pebble_Square_5", 140, 0.9, 1.7, 45.0, 5],
	["Petal_1", 150, 0.6, 1.0, 35.0, 6],
	["Petal_4", 150, 0.6, 1.0, 35.0, 6],
]
# камені стежки (великі плити рідше): [модель, вага]
const PATH_STONES := [
	["RockPath_Round_Small_1", 4], ["RockPath_Round_Small_2", 4], ["RockPath_Round_Small_3", 4],
	["RockPath_Square_Small_1", 4], ["RockPath_Square_Small_2", 4], ["RockPath_Square_Small_3", 4],
	["RockPath_Round_Wide", 2], ["RockPath_Square_Wide", 2], ["RockPath_Round_Thin", 2], ["RockPath_Square_Thin", 2],
]

static var _proto_cache := {}
static var _dark_cache := {}


static func available() -> bool:
	return ResourceLoader.exists(DIR % "Pine_5")


static func near_path(q: Vector2, w: float) -> bool:
	for i in PATH.size() - 1:
		var a: Vector2 = PATH[i]
		var ba: Vector2 = PATH[i + 1] - a
		var t := clampf((q - a).dot(ba) / ba.dot(ba), 0.0, 1.0)
		if q.distance_to(a + ba * t) < w:
			return true
	return false


static func swamp_sd(p: Vector3) -> float:
	## Те саме, що в world_outer.gd: відстань до берега болота (від'ємна — у воді).
	var d := Vector2(p.x - SWAMP_C.x, p.z - SWAMP_C.z)
	var a := atan2(d.y, d.x)
	return d.length() - 18.0 * (1.0 + 0.22 * sin(3.0 * a + 1.0) + 0.13 * sin(5.0 * a + 2.0) + 0.09 * sin(2.0 * a + 0.5))


static func build(parent: Node3D, pts: Array) -> Array:
	## pts — позиції дерев (Vector3). Повертає перешкоди [x, z, r, h] для каменів.
	var obst: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7171
	_trees(parent, pts, rng)
	_ground(parent, rng, obst)
	_path_stones(parent, rng)
	return obst


# ------------------------------------------------------------------ завантаження моделей

static func _proto(id: String) -> Array:
	## [меш, як меш стоїть у моделі]
	if _proto_cache.has(id):
		return _proto_cache[id]
	var root: Node3D = (load(DIR % id) as PackedScene).instantiate()
	var mi: MeshInstance3D = root.find_children("*", "MeshInstance3D", true, false)[0]
	var res := [mi.mesh, Models._rel(mi, root)]
	root.free()
	_proto_cache[id] = res
	return res


static func _mesh(id: String, tinted: bool) -> Mesh:
	## Для дерев — копія меша, де кожен матеріал читає колір екземпляра (темніше/світліше дерево).
	var base: Mesh = _proto(id)[0]
	if not tinted:
		return base
	if _dark_cache.has(id):
		return _dark_cache[id]
	var m: Mesh = base.duplicate()
	for s in m.get_surface_count():
		var mat := m.surface_get_material(s)
		if mat is BaseMaterial3D:
			var d := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
			d.vertex_color_use_as_albedo = true
			m.surface_set_material(s, d)
	_dark_cache[id] = m
	return m


static func _emit(parent: Node3D, groups: Dictionary, vis: float, shadow: bool, tinted: bool) -> void:
	for key in groups.keys():
		var g: Dictionary = groups[key]
		var items: Array = g["items"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = tinted
		mm.mesh = _mesh(g["id"], tinted)
		mm.instance_count = items.size()
		for i in items.size():
			mm.set_instance_transform(i, items[i][0])
			if tinted:
				mm.set_instance_color(i, items[i][1])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = vis
		mmi.visibility_range_end_margin = 15.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		parent.add_child(mmi)


static func _add(groups: Dictionary, key: String, id: String, xf: Transform3D, col: Color) -> void:
	if not groups.has(key):
		groups[key] = {"id": id, "items": []}
	(groups[key]["items"] as Array).append([xf, col])


# ------------------------------------------------------------------ дерева

static func _trees(parent: Node3D, pts: Array, rng: RandomNumberGenerator) -> void:
	var total := 0
	for t in TREES:
		total += int(t[4])
	var groups_dark := {}
	var groups_far := {}
	for p in pts:
		var pos: Vector3 = p
		var w := rng.randi() % total
		var tr: Array = TREES[0]
		for t in TREES:
			w -= int(t[4])
			if w < 0:
				tr = t
				break
		var dark := Vector2(pos.x - C.x, pos.z - C.z).length() < DARK_R
		var h := rng.randf_range(tr[2], tr[3]) * (1.0 if dark else FAR_SCALE)
		var s := h / float(tr[1])
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(pos.x, 0.0, pos.z)) * (_proto(tr[0])[1] as Transform3D)
		var dk := rng.randf_range(DARK_MIN, DARK_MAX) if dark else rng.randf_range(0.86, 1.0)
		var col := Color(dk * 0.92, dk, dk * 0.9) if dark else Color(dk, dk, dk)
		var key := "%d_%d_%s" % [floori(pos.x / CHUNK), floori(pos.z / CHUNK), tr[0]]
		_add(groups_dark if dark else groups_far, key, tr[0], xf, col)
	_emit(parent, groups_dark, TREE_VIS, true, true)
	_emit(parent, groups_far, 170.0, true, true)


# ------------------------------------------------------------------ підлісок

static func _ok(p: Vector3, path_w: float) -> bool:
	var q := Vector2(p.x, p.z)
	return swamp_sd(p) > 2.5 and not ForesterSite.near(q, 0.4) and not near_path(q, path_w)


static func _ground(parent: Node3D, rng: RandomNumberGenerator, obst: Array) -> void:
	for g in GROUND:
		var id: String = g[0]
		var n: int = g[1]
		var cl: int = g[5]
		var is_rock := id.begins_with("Rock_Medium")
		var small := id.begins_with("Pebble") or id.begins_with("Petal")
		var path_w := 0.5 if small else (2.2 if is_rock else 1.4)
		var groups := {}
		var placed := 0
		var tries := 0
		var proto_xf: Transform3D = _proto(id)[1]
		while placed < n and tries < n * 8:
			tries += 1
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * (R + 4.0)
			var c := C + Vector3(cos(a) * d, 0, sin(a) * d)
			for k in cl:
				if placed >= n:
					break
				var p := c
				if cl > 1:
					var ka := rng.randf() * TAU
					var kd := rng.randf_range(0.2, 2.0)
					p = c + Vector3(cos(ka) * kd, 0, sin(ka) * kd)
				if not _ok(p, path_w):
					continue
				var s := rng.randf_range(g[2], g[3])
				var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), p) * proto_xf
				var key := "%d_%d" % [floori(p.x / CHUNK), floori(p.z / CHUNK)]
				_add(groups, key, id, xf, Color.WHITE)
				if is_rock:
					obst.append([p.x, p.z, 1.2 * s, 1.5])
				placed += 1
		_emit(parent, groups, g[4], false, false)


# ------------------------------------------------------------------ стежка з каменів

static func _path_stones(parent: Node3D, rng: RandomNumberGenerator) -> void:
	var total := 0
	for st in PATH_STONES:
		total += int(st[1])
	var groups := {}
	for i in PATH.size() - 1:
		var a: Vector2 = PATH[i]
		var b: Vector2 = PATH[i + 1]
		var seg := a.distance_to(b)
		var dir := (b - a) / seg
		var side := Vector2(-dir.y, dir.x)
		var t := 0.0
		while t < seg:
			var w := rng.randi() % total
			var id: String = PATH_STONES[0][0]
			for st in PATH_STONES:
				w -= int(st[1])
				if w < 0:
					id = st[0]
					break
			var q := a + dir * t + side * rng.randf_range(-0.35, 0.35)
			var yaw := atan2(dir.x, dir.y) + rng.randf_range(-0.5, 0.5)
			var s := rng.randf_range(0.9, 1.15)
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3(q.x, 0.02, q.y)) * (_proto(id)[1] as Transform3D)
			_add(groups, "path_" + id, id, xf, Color.WHITE)
			t += rng.randf_range(1.1, 1.7)
	_emit(parent, groups, 110.0, false, false)
