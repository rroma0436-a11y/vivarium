class_name ForesterSite
## Місце будинку лісника: північний ліс, ~10 м на південь від берега болота (болото — SWAMP_C у world_outer.gd).
## Двері будинку дивляться на південь (+z), до дороги з села. Тут же — «галявина»: ділянка, де ліс не росте.

const C := Vector3(-24.0, 0, -366.3)        # центр будинку (середина підлоги) у світі
const CLEAR := Rect2(-9.0, -9.5, 18.0, 19.0)   # галявина навколо будинку: x, z відносно центру (ширина, глибина)


static func near(q: Vector2, margin := 0.0) -> bool:
	## Чи точка (x, z) світу — на галявині лісника (дерева, гриби й трави тут не ростуть).
	return CLEAR.grow(margin).has_point(Vector2(q.x - C.x, q.y - C.z))


static func area_world() -> Rect2:
	## Те саме в координатах світу — для Bazaar.extra_areas (тут діють стіни й підлога будинку).
	return Rect2(C.x + CLEAR.position.x, C.z + CLEAR.position.y, CLEAR.size.x, CLEAR.size.y)
