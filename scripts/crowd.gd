class_name Crowd
## Рухомі перешкоди на фермі: працівники, корови, коні. Кожен записується сюди (add) і стає колом для інших —
## тоді Obstacles.steer/push_out обходять їх так само, як хату чи криницю (кожен рух рахує сам рухомий).
## Для тварин тут же — список нерухомих перешкод (без низьких калюж і без стін сараїв, куди вони заходять).

static var agents: Array = []              # [вузол, радіус]
static var version := 0                    # змінюється, коли перебудовано список нерухомих перешкод
static var _sl: Array = []
static var _sl_n := -1


static func add(n: Node3D, r: float) -> void:
	for a in agents:
		if a[0] == n:
			a[1] = r
			return
	agents.append([n, r])
	n.tree_exiting.connect(func(): Crowd.remove(n))


static var hero: Node3D                    # головний герой (Ніка): усі ходячі персонажі її обходять
const HERO_R := 0.3


static func hero_circle(me: Node3D, dist := 8.0, extra := 0.0) -> Array:
	## Коло головного героя як рухомої перешкоди для інших (порожньо, якщо це сам герой, він схований чи далеко).
	## extra — запас для великих тварин (кінь довгий: коло навколо центру мусить покривати все тіло).
	if hero == null or not is_instance_valid(hero) or hero == me or not hero.visible:
		return []
	var m = hero.get("main")
	if m != null and String(m.get("_mount_state")) in ["ride", "mount", "dismount"]:
		return []                                 # герой верхи чи в транспорті — він сам частина того, що їде
	var c := Vector2(hero.position.x, hero.position.z)
	if c.distance_to(Vector2(me.position.x, me.position.z)) > dist:
		return []
	return [[c, HERO_R + extra, 2.0]]


static func remove(n: Node3D) -> void:
	for i in range(agents.size() - 1, -1, -1):
		if agents[i][0] == n or not is_instance_valid(agents[i][0]):
			agents.remove_at(i)


static func near(me: Node3D, dist := 8.0) -> Array:
	## Кола інших учасників поблизу me — у форматі Obstacles: [центр (x, z), радіус, висота].
	var out: Array = []
	var mp := Vector2(me.position.x, me.position.z)
	for a in agents:
		var n = a[0]
		if n == me or not is_instance_valid(n) or not n.visible:
			continue
		if n.has_method("crowd_active") and not n.crowd_active():
			continue
		var c := Vector2(n.position.x, n.position.z)
		if c.distance_to(mp) > dist:
			continue
		out.append([c, float(a[1]), 2.0])
	return out


static func animal_static() -> Array:
	## Нерухомі перешкоди для тварин: паркан, хати, дерева, стоги… Не береться низьке (ставки) й стіни сараїв.
	var n := Obstacles.items.size() + Obstacles.outer.size()
	if n != _sl_n:
		_sl_n = n
		version += 1
		_sl = []
		for it in Obstacles.items + Obstacles.outer:
			var r := float(it[1])
			var h := float(it[2])
			if h < 0.4 or (r >= 4.5 and h == 3.0):
				continue
			_sl.append(it)
	return _sl


static func within(list: Array, p: Vector3, dist: float) -> Array:
	## Лише ті перешкоди зі списку, що поблизу p (щоб кожного кадру не перебирати весь світ).
	var out: Array = []
	var q := Vector2(p.x, p.z)
	for it in list:
		if (it[0] as Vector2).distance_to(q) < dist + float(it[1]):
			out.append(it)
	return out
