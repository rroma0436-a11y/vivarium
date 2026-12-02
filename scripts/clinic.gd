extends RefCounted
## Медпункт на краю нового села, біля річки (праворуч від мосту, між річкою й дорогою до крайніх хат).
## Модель assets/models/clinic.glb: оболонка з Meshy (дерев'яний будиночок із ґанком і червоним хрестом), вирізаний
## дверний проріз, стулка дверей (Door — початок координат на завісах), інтер'єр (Walls, Floor, Windows) і меблі.
## Усе вмонтоване в механізми Bazaar: стіни й підлога з колайдерами, «будівля» (камера зсередини, світло),
## двері, що відчиняються, меблі, на які Ніка може сісти чи лягти. Тут працює медсестра (nurse.gd).
## Система координат медпункту: початок — земля під серединою кімнати, +z — до дверей і ґанку, метри.

const FILE := "res://assets/models/clinic.glb"
const C := Vector3(-16.25, 0.0, 114.18)       # середина кімнати у світі
const YAW := 0.326                            # фасад дивиться на дорогу від мосту до крайніх хат
const FLOOR := 0.8                            # підлога кімнати й ґанку над землею
const ROOM := AABB(Vector3(-2.02, 0.0, -2.12), Vector3(4.04, 3.85, 4.27))
const DOOR_X := Vector2(-0.5, 0.5)

# точки (у системі медпункту): шлях від дороги до дверей і місця роботи медсестри
const PATH_END := Vector3(0.2, 0, 6.0)        # біля дороги
const STEPS := Vector3(0.2, 0, 5.15)          # біля сходів ґанку
const PORCH := Vector3(0.2, FLOOR, 3.15)      # на ґанку перед дверима
const DOOR_AT := Vector3(0.0, FLOOR, 2.6)
const INSIDE := Vector3(0.0, FLOOR, 1.55)     # одразу за дверима
const HUB := Vector3(0.1, FLOOR, 0.3)         # посеред кімнати
const DESK_SIDE := Vector3(-1.0, FLOOR, 0.3)  # збоку від свого стільця
const SEAT := Vector3(-1.0, FLOOR, -0.2)      # сидить за столом (лицем до –x)
const CAB_SPOT := Vector3(-1.2, FLOOR, 1.75)  # перед шафою з ліками (лицем до –x)
const COUCH_SPOT := Vector3(0.95, FLOOR, -1.05)
const WASH_SPOT := Vector3(1.3, FLOOR, 1.75)
const WINDOW_SPOT := Vector3(0.0, FLOOR, -1.55)
const SHELF_SPOT := Vector3(-1.25, FLOOR, -0.95)

var bz                                        # Bazaar
var holder: Node3D
var door: MeshInstance3D
var b: Dictionary = {}                        # «будівля» для Bazaar.buildings
var lamp: OmniLight3D
var lamp_mi: MeshInstance3D
var _lamp_mat: StandardMaterial3D


func w(p: Vector3) -> Vector3:
	## Точка медпункту → світ.
	return holder.global_transform * p if holder else C + Basis(Vector3.UP, YAW) * p


func wdir(d: Vector3) -> Vector3:
	return Basis(Vector3.UP, YAW) * d


func near(p: Vector3, r := 9.0) -> bool:
	return Vector2(p.x - C.x, p.z - C.z).length() < r


func build(bazaar) -> void:
	bz = bazaar
	if not ResourceLoader.exists(FILE):
		return
	holder = Node3D.new()
	holder.name = "Медпункт"
	bz.add_child(holder)
	holder.global_transform = Transform3D(Basis(Vector3.UP, YAW), C)
	var inst: Node3D = load(FILE).instantiate()
	holder.add_child(inst)
	var body := inst.find_child("Body", true, false) as MeshInstance3D
	if body:
		body.visibility_range_end = 260.0
		body.visibility_range_end_margin = 10.0
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	door = inst.find_child("Door", true, false) as MeshInstance3D
	if door:
		door.visibility_range_end = 80.0
		door.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	for nm in ["Walls", "Floor", "Windows"]:
		var mi := inst.find_child(nm, true, false) as MeshInstance3D
		if mi:
			mi.visibility_range_end = 70.0
	b = {"node": holder, "kind": "clinic", "roofs": [], "box": ROOM, "name": "Медпункт", "furn": []}
	_colliders()
	_furniture(inst)
	bz.buildings.append(b)
	if door:
		bz._add_door(door, holder, false)
	bz.map_houses.append([C.x, C.z])
	_path()
	_make_lamp(inst)


func _box(body: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	body.add_child(cs)
	cs.global_transform = holder.global_transform * Transform3D(Basis(), center)


func _wall(x0: float, x1: float, z0: float, z1: float, y0 := 0.0, y1 := 4.2) -> void:
	_box(bz.walls, Vector3((x0 + x1) / 2.0, (y0 + y1) / 2.0, (z0 + z1) / 2.0), Vector3(x1 - x0, y1 - y0, z1 - z0))


func _colliders() -> void:
	# стіни кімнати (від внутрішньої площини до зовнішньої обшивки); у передній — дверний проріз
	_wall(-2.62, -2.02, -2.65, 2.68)              # ліва
	_wall(2.02, 2.62, -2.65, 2.68)                # права
	_wall(-2.62, 2.62, -2.65, -2.12)              # задня
	_wall(-2.62, DOOR_X.x, 2.15, 2.68)            # передня, ліворуч від дверей
	_wall(DOOR_X.y, 2.62, 2.15, 2.68)             # передня, праворуч від дверей
	_wall(DOOR_X.x - 0.2, DOOR_X.y + 0.2, 2.15, 2.68, 2.84, 4.2)   # над дверима
	# стовпчики ґанку
	for px in [-2.36, -0.455, 2.34]:
		_wall(px - 0.16, px + 0.16, 3.87, 4.2, 0.0, 3.2)
	# край ґанку (знизу на нього не вилізти — лише сходами)
	_wall(-2.66, -0.96, 4.38, 4.48, 0.0, FLOOR)
	_wall(0.92, 2.66, 4.38, 4.48, 0.0, FLOOR)
	_wall(-2.7, -2.6, 2.6, 4.48, 0.0, FLOOR)
	_wall(2.6, 2.7, 2.6, 4.48, 0.0, FLOOR)
	# підлога: кімната з порогом, ґанок і дві сходинки
	_box(bz.floors, Vector3(0, FLOOR - 0.2, 0.25), Vector3(4.1, 0.4, 4.8))
	_box(bz.floors, Vector3(0, FLOOR - 0.2, 3.5), Vector3(5.25, 0.4, 1.9))
	_box(bz.floors, Vector3(-0.03, 0.54 - 0.15, 4.52), Vector3(1.86, 0.3, 0.18))
	_box(bz.floors, Vector3(-0.03, 0.27 - 0.12, 4.69), Vector3(1.86, 0.24, 0.18))


func _furniture(inst: Node) -> void:
	for nm in ["Desk", "Chair1", "Chair2", "Couch", "Screen", "Cabinet", "WallShelf", "Washstand", "Posters", "Measure", "CoatRack", "Lamp"]:
		var mi := inst.find_child(nm, true, false) as MeshInstance3D
		if mi == null:
			continue
		mi.visibility_range_end = 45.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		match nm:
			"Desk":
				mi.name = "МедпунктСтіл"              # Bazaar.table_of шукає стіл за назвою
				bz._solid(mi, true)
				bz._furn(mi, "drink", b)
			"Couch":
				bz._solid(mi, true)
				bz._furn(mi, "lie", b)
			"Chair1", "Chair2":
				bz._solid_box(mi)
				bz._furn(mi, "sit", b)
			"Cabinet", "Washstand":
				bz._solid(mi, true)
			"Screen":
				bz._solid_box(mi)
			"Lamp":
				lamp_mi = mi


func _path() -> void:
	## Стежка від дороги до сходів ґанку (тим самим матеріалом, що й дороги базару).
	var rd := bz.root.find_child("Дороги", true, false) as MeshInstance3D if bz.root else null
	var mat: Material = rd.get_active_material(0) if rd else null
	if mat == null:
		mat = Util.mat(Color(0.78, 0.6, 0.45), 1.0)
	var mi := MeshInstance3D.new()
	mi.name = "МедпунктСтежка"
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.5, 2.2)
	mi.mesh = pm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	mi.position = Vector3(0.05, 0.012, 5.85)


func _make_lamp(_inst: Node) -> void:
	## Лампа під стелею: світить, коли медсестра на роботі, а надворі смеркає.
	lamp = OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.9, 0.72)
	lamp.omni_range = 5.5
	lamp.light_energy = 1.2
	lamp.shadow_enabled = false
	lamp.visible = false
	holder.add_child(lamp)
	lamp.position = Vector3(0, 2.9, 0)
	if lamp_mi:
		_lamp_mat = StandardMaterial3D.new()
		_lamp_mat.albedo_color = Color(1.0, 0.95, 0.8)
		_lamp_mat.emission_enabled = true
		_lamp_mat.emission = Color(1.0, 0.85, 0.55)
		_lamp_mat.emission_energy_multiplier = 2.0


func set_light(on: bool) -> void:
	if lamp == null or lamp.visible == on:
		return
	lamp.visible = on
	if lamp_mi and _lamp_mat and lamp_mi.mesh:
		for i in lamp_mi.mesh.get_surface_count():
			var m := lamp_mi.mesh.surface_get_material(i)
			if m and m.resource_name == "bulb":
				lamp_mi.set_surface_override_material(i, _lamp_mat if on else null)


func is_inside(p: Vector3) -> bool:
	## Точка в кімнаті медпункту.
	if holder == null:
		return false
	var q := holder.global_transform.affine_inverse() * (p + Vector3(0, 0.5, 0))
	return ROOM.grow(-0.05).has_point(q)
