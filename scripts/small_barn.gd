extends Node3D
## Невеликий хлів на одну тварину: дощані стіни, двосхилий черепичний дах, двері на завісах.
## Двері самі відчиняються, коли тварина (або Ніка) підходить, і зачиняються за нею.
## Будується в локальних координатах: двері — на передній стіні (+Z), тварина заходить у напрямку −Z.

const W := 3.6           # ширина (уздовж передньої стіни)
const D := 4.0           # глибина
const H := 2.3           # висота стін
const RIDGE := 1.15      # висота гребеня над стінами
const DOOR_W := 1.5
const DOOR_H := 2.0

var animal: Node3D = null
var _door: Node3D
var _open := 0.0
var _t := 0.0


func build(at: Vector3, yaw: float, title := "Хлів") -> void:
	position = at
	rotation.y = yaw
	name = title
	var wood := Util.mat(Color(0.52, 0.37, 0.24), 0.9)
	var dark := Util.mat(Color(0.36, 0.25, 0.16), 0.9)
	var tile_a := Util.mat(Color(0.66, 0.29, 0.18), 0.75)
	var tile_b := Util.mat(Color(0.58, 0.24, 0.15), 0.75)
	var hay := Util.mat(Color(0.85, 0.72, 0.38), 1.0)
	var hw := W * 0.5
	var hd := D * 0.5
	# стіни з дошок: задня, бокові, передня з прорізом під двері
	add_child(Util.box(Vector3(W, H, 0.12), wood, Vector3(0, H * 0.5, -hd)))
	for sx in [-1.0, 1.0]:
		add_child(Util.box(Vector3(0.12, H, D), wood, Vector3(sx * hw, H * 0.5, 0)))
	var side := (W - DOOR_W) * 0.5
	for sx in [-1.0, 1.0]:
		add_child(Util.box(Vector3(side, H, 0.12), wood, Vector3(sx * (hw - side * 0.5), H * 0.5, hd)))
	add_child(Util.box(Vector3(DOOR_W, H - DOOR_H, 0.12), wood, Vector3(0, DOOR_H + (H - DOOR_H) * 0.5, hd)))
	# шви між дошками й кутові стовпи — темніші
	for k in range(1, 6):
		var x := -hw + W * k / 6.0
		if absf(x) > DOOR_W * 0.5 + 0.05:
			add_child(Util.box(Vector3(0.03, H, 0.02), dark, Vector3(x, H * 0.5, hd + 0.065)))
		add_child(Util.box(Vector3(0.03, H, 0.02), dark, Vector3(x, H * 0.5, -hd - 0.065)))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_child(Util.box(Vector3(0.18, H, 0.18), dark, Vector3(sx * hw, H * 0.5, sz * hd)))
	# фронтони (трикутники над передньою й задньою стіною) — сходинками з дощок
	for sz in [-1.0, 1.0]:
		for k in 5:
			var y := H + RIDGE * (k + 0.5) / 5.0
			var w := W * (1.0 - (k + 0.5) / 5.0)
			add_child(Util.box(Vector3(w, RIDGE / 5.0 + 0.01, 0.1), wood, Vector3(0, y, sz * hd)))
	# двосхилий дах: ряди черепиці внапуск, гребінь зверху
	var slope := Vector2(hw + 0.35, RIDGE + 0.12).length()
	var ang := atan2(RIDGE + 0.12, hw + 0.35)
	var rows := 6
	for sx in [-1.0, 1.0]:
		for k in rows:
			var t := (k + 0.5) / rows
			var dx: float = (hw + 0.35) * (1.0 - t)
			var y: float = H - 0.12 + (RIDGE + 0.12) * t
			var tile := Util.box(Vector3(slope / rows + 0.12, 0.07, D + 0.6), tile_a if k % 2 == 0 else tile_b,
				Vector3(sx * dx, y + 0.08, 0))
			tile.rotation.z = -sx * ang
			add_child(tile)
		# хвилясті «спинки» черепиці вздовж схилу
		for j in 9:
			var z := -hd - 0.2 + (D + 0.4) * j / 8.0
			var rib := Util.box(Vector3(slope, 0.05, 0.08), tile_b, Vector3(sx * (hw + 0.35) * 0.5, H - 0.12 + (RIDGE + 0.12) * 0.5 + 0.14, z))
			rib.rotation.z = -sx * ang
			add_child(rib)
	add_child(Util.cyl(0.11, 0.11, D + 0.7, tile_b, Vector3(0, H + RIDGE + 0.16, 0), Vector3(90, 0, 0)))
	# усередині — сіно на долівці
	add_child(Util.box(Vector3(W - 0.4, 0.12, D - 0.4), hay, Vector3(0, 0.06, 0)))
	# двері на завісах (завіси — з лівого боку прорізу)
	_door = Node3D.new()
	_door.position = Vector3(-DOOR_W * 0.5, 0, hd + 0.02)
	add_child(_door)
	_door.add_child(Util.box(Vector3(DOOR_W - 0.04, DOOR_H - 0.04, 0.07), wood, Vector3(DOOR_W * 0.5, DOOR_H * 0.5, 0)))
	for y in [0.35, DOOR_H - 0.35]:
		_door.add_child(Util.box(Vector3(DOOR_W - 0.1, 0.12, 0.04), dark, Vector3(DOOR_W * 0.5, y, 0.05)))
	var brace := Util.box(Vector3(0.1, Vector2(DOOR_W - 0.2, DOOR_H - 0.7).length(), 0.04), dark, Vector3(DOOR_W * 0.5, DOOR_H * 0.5, 0.05))
	brace.rotation.z = atan2(DOOR_W - 0.2, DOOR_H - 0.7)
	_door.add_child(brace)
	# стіни — перешкоди (крізь передню стіну — лише в двері)
	var gx := global_transform
	var pts: Array = [Vector3(-hw, 0, -hd), Vector3(hw, 0, -hd), Vector3(-hw, 0, hd), Vector3(hw, 0, hd), Vector3(-hw, 0, 0), Vector3(hw, 0, 0), Vector3(0, 0, -hd)]
	for p in pts:
		var q: Vector3 = gx * p
		Obstacles.add_outer(q.x, q.z, 0.5, 2.3)
	Obstacles.finish()


func door_out() -> Vector3:
	## Точка надворі просто перед дверима.
	return to_global(Vector3(0, 0, D * 0.5 + 1.0))


func door_in() -> Vector3:
	## Куди тварина заходить від дверей (усередину, у світі).
	return to_global(Vector3(0, 0, -0.6)) - door_out()


func _process(delta: float) -> void:
	if _door == null:
		return
	_t -= delta
	if _t <= 0.0:
		_t = 0.2
		var want := 0.0
		var dp := door_out()
		if animal and is_instance_valid(animal) and animal.visible and animal.global_position.distance_to(dp) < 3.6:
			want = 1.0
		var m := get_tree().root.get_node_or_null("Main")
		if m:
			for k in ["girl", "kid"]:
				var n = m.get(k)
				if n is Node3D and is_instance_valid(n) and (n as Node3D).global_position.distance_to(dp) < 2.2:
					want = 1.0
		set_meta("want", want)
	var w := float(get_meta("want", 0.0))
	if absf(_open - w) > 0.001:
		_open = move_toward(_open, w, delta * 1.4)
		_door.rotation.y = -deg_to_rad(105.0) * _open
