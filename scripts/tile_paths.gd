extends RefCounted
class_name TilePaths
## Плитка з каменів (Quaternius «Stylized Nature MegaKit», CC0 — RockPath_*) уздовж стежок і доріг до хат і ферми.
## Лінії збираються по ходу будови світу (add_line / add_poly), а в кінці flush() малює все MultiMesh-шматками
## й ховає далекі — щоб на телефоні не гальмувало. Піщана дорога під плиткою лишається (без щілин між каменями).

const STONES := ["RockPath_Round_Small_1", "RockPath_Round_Small_2", "RockPath_Round_Small_3",
	"RockPath_Square_Small_1", "RockPath_Square_Small_2", "RockPath_Square_Small_3"]
const CHUNK := 40.0
const VIS := 60.0                  # далі цього плитку не малюємо (піщана дорога під нею лишається)
const LANE := 1.1                  # ширина одного ряду плиток, м
const STEP := 1.0                  # крок уздовж дороги, м
const Y := 0.02

static var _groups := {}
static var _used := {}


static func reset() -> void:
	_groups.clear()
	_used.clear()


static func add_line(a: Vector2, b: Vector2, width: float, trim := 0.0) -> void:
	## Рівна ділянка від a до b (світові x, z); trim — скільки відступити від початку (щоб не лізти на головну дорогу).
	var d := b - a
	var L := d.length()
	if L < 0.5 or not NorthForest.available():
		return
	var dir := d / L
	_walk([a + dir * trim, b], width)


static func add_poly(pts: Array, width: float) -> void:
	if pts.size() < 2 or not NorthForest.available():
		return
	_walk(pts, width)


static func _walk(pts: Array, width: float) -> void:
	var lanes := maxi(1, roundi(width / LANE))
	var lane_w := width / lanes
	var sc_base := clampf(lane_w / 1.15, 0.7, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9090 + int(Vector2(pts[0]).x * 13.0 + Vector2(pts[0]).y * 7.0)
	var carry := STEP * 0.5
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var seg := a.distance_to(b)
		if seg < 0.001:
			continue
		var dir := (b - a) / seg
		var side := Vector2(-dir.y, dir.x)
		var t := carry
		while t <= seg:
			var c := a + dir * t
			for k in lanes:
				var off := (k - (lanes - 1) * 0.5) * lane_w + rng.randf_range(-0.1, 0.1)
				var q := c + side * off + dir * rng.randf_range(-0.2, 0.2)
				var cell := Vector2i(floori(q.x / 0.75), floori(q.y / 0.75))
				if _used.has(cell):
					continue                       # на розгалуженнях маршрути збігаються — не кладемо плитку двічі
				_used[cell] = true
				var id: String = STONES[rng.randi() % STONES.size()]
				var yaw := atan2(dir.x, dir.y) + rng.randf_range(-0.45, 0.45) + (PI if rng.randf() < 0.5 else 0.0)
				var s := sc_base * rng.randf_range(0.92, 1.08)
				var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3(q.x, Y, q.y)) * (NorthForest._proto(id)[1] as Transform3D)
				NorthForest._add(_groups, "t_%d_%d_%s" % [floori(q.x / CHUNK), floori(q.y / CHUNK), id], id, xf, Color.WHITE)
			t += STEP * rng.randf_range(0.9, 1.1)
		carry = t - seg


static func flush(parent: Node3D) -> void:
	if _groups.is_empty():
		return
	NorthForest._emit(parent, _groups, VIS, false, false)
	reset()
